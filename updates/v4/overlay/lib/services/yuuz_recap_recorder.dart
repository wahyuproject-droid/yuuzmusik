import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:path/path.dart' as p;
import 'package:streambeats/core/models/exported.dart';
import 'package:streambeats/services/db/db_provider.dart';

/// Local-only, measured playback intervals. No retrospective estimates.
class YuuzRecapRecorder {
  static final instance = YuuzRecapRecorder._();
  YuuzRecapRecorder._();
  final _clock = Stopwatch()..start();
  int? _lastTime;
  int? _lastPosition;
  Track? _track;
  String? _day;
  int _pending = 0;
  int _sessionCounter = 0;
  String? _sessionId;
  String? _sessionTrack;
  int? _sessionPosition;
  Future<void> _writes = Future.value();
  File get _file => File(p.join(DBProvider.appSuppDir, 'yuuz_recap.jsonl'));

  static String dateKey(DateTime d) => d.year.toString().padLeft(4,'0') + '-' +
      d.month.toString().padLeft(2,'0') + '-' + d.day.toString().padLeft(2,'0');

  void observe(Track? track, Duration position, bool playing) {
    if (!playing || track == null || track.id == 'Null' || track.id.isEmpty) {
      reset(); return;
    }
    final now = _clock.elapsedMilliseconds;
    final day = dateKey(DateTime.now());
    final pos = position.inMilliseconds;
    final newSession = _sessionTrack != track.id || _sessionId == null ||
        (pos < 3000 && (_sessionPosition ?? 0) > 15000);
    if (newSession) {
      reset();
      _sessionTrack = track.id;
      _sessionId = DateTime.now().microsecondsSinceEpoch.toString() + '-' + (++_sessionCounter).toString();
    }
    _sessionPosition = pos;
    if (_track?.id != track.id || _day != day) {
      reset();
      _track = track; _day = day;
    }
    if (_lastTime != null && _lastPosition != null) {
      final elapsed = now - _lastTime!;
      final advanced = pos - _lastPosition!;
      // Ignore jumps, long stalls, seeks and repeated position events.
      if (elapsed > 0 && elapsed <= 2500 && advanced > 0 && advanced <= elapsed * 4 + 300) {
        _pending += math.min(elapsed, advanced);
      }
    }
    _lastTime = now; _lastPosition = pos;
    if (_pending >= 10000) unawaited(flush());
  }

  void reset() {
    if (_pending > 0) unawaited(flush());
    _lastTime = null; _lastPosition = null; _track = null; _day = null;
  }

  Future<void> flush() {
    final track = _track;
    final day = _day;
    if (_pending > 0 && track != null && day != null) {
      final row = jsonEncode({'day':day,'id':track.id,'title':track.title,
        'artists':track.artists.map((a) => a.name).toList(),'ms':_pending,
        'cover':track.thumbnail.urlLow ?? track.thumbnail.url,'session':_sessionId});
      _pending = 0;
      _writes = _writes.then((_) async {
        try { await _file.writeAsString(row + '\n', mode: FileMode.append, flush: true); }
        catch (_) { /* Never interrupt audio playback if storage fails. */ }
      });
    }
    return _writes;
  }

  Future<List<Map<String,dynamic>>> read() async {
    await flush();
    if (!await _file.exists()) return [];
    final rows = <Map<String,dynamic>>[];
    for (final line in await _file.readAsLines()) {
      try {
        final obj = jsonDecode(line);
        if (obj is Map<String,dynamic>) rows.add(obj);
      } catch (_) {}
    }
    return rows;
  }
}
