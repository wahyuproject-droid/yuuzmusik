import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:streambeats/core/models/exported.dart' hide Lyrics;
import 'package:streambeats/core/models/lyrics_models.dart';

/// Automatic metadata lookup; no account or API key required.
/// Only request song metadata, never user identifiers or playback history.
class YuuzAutoLyrics {
  static Future<Lyrics?> fetch(Track track) async {
    final title = track.title.trim();
    final artist = track.artists.map((a) => a.name.trim()).where((a) => a.isNotEmpty).join(', ');
    if (title.isEmpty || artist.isEmpty || track.id == 'Null') return null;
    final duration = track.durationMs?.toInt();
    try {
      final uri = Uri.https('lrclib.net', '/api/get', {
        'track_name': title, 'artist_name': artist,
        if (track.album?.title.isNotEmpty == true) 'album_name': track.album!.title,
        if (duration != null && duration > 0) 'duration': (duration / 1000).round().toString(),
      });
      final response = await http.get(uri, headers: {'User-Agent':'YuuZMusik/4.0 (metadata lyrics lookup)','Accept':'application/json'}).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 || response.bodyBytes.length > 512000) return null;
      final result = jsonDecode(utf8.decode(response.bodyBytes));
      if (result is! Map || result['instrumental'] == true) return null;
      final plain = result['plainLyrics'] as String? ?? '';
      final synced = result['syncedLyrics'] as String?;
      if (plain.trim().isEmpty && (synced?.trim().isEmpty ?? true)) return null;
      final actualDuration = result['duration'];
      if (duration != null && duration > 0 && actualDuration is num && (actualDuration - duration/1000).abs() > 3) return null;
      return Lyrics(id: 'lrclib:'+result['id'].toString(), artist: artist, title: title,
        album: track.album?.title, lyricsPlain: plain, lyricsSynced: synced,
        duration: ((duration ?? 0)/1000).round().toString(), provider: LyricsProvider.plugin,
        mediaID: track.id, url: 'https://lrclib.net');
    } catch (_) { return null; }
  }
}
