"""Apply V4 preview to the verified V3.3.0 source ZIP. Fail closed on mismatches."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
here = Path(__file__).resolve().parent

def edit(path, old, new, count=1):
    p = root / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != count:
        raise RuntimeError(f"Unexpected anchor count: {path}: {s.count(old)}")
    p.write_text(s.replace(old, new), encoding="utf-8")

# Keep the established package identifier and signing configuration.
edit("pubspec.yaml", "version: 3.3.0+13", "version: 4.0.0-dev.6+19")
for file in (here / "overlay").rglob("*"):
    if file.is_file():
        dest = root / file.relative_to(here / "overlay")
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(file, dest)

p = "lib/core/models/lyrics_models.dart"
edit(p, "class ParsedLyric {", """class TimedLyricWord {
  final String text;
  final Duration start;
  const TimedLyricWord(this.text, this.start);
}

class ParsedLyric {""")
edit(p, "  Duration start;\n", "  Duration start;\n  final List<TimedLyricWord> words;\n")
edit(p, "    required this.start,\n", "    required this.start,\n    this.words = const [],\n")
# Parse standard LRC and enhanced LRC; fractions have 1–3 digits.
f = root / p
s = f.read_text(encoding="utf-8")
start = s.index("  void parseLyrics(String syncedLyrics) {")
end = s.index("  @override", start)
s = s[:start] + r'''  void parseLyrics(String syncedLyrics) {
    lyrics.clear();
    final lineTag = RegExp(r'\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]');
    final wordTag = RegExp(r'<(\d+):(\d{1,2})(?:[.:](\d{1,3}))?>');
    Duration time(Match m) => Duration(
      minutes: int.parse(m.group(1)!),
      seconds: int.parse(m.group(2)!),
      milliseconds: int.parse((m.group(3) ?? '').padRight(3, '0')),
    );
    for (final raw in syncedLyrics.split('\n')) {
      final tags = lineTag.allMatches(raw).toList();
      if (tags.isEmpty) continue;
      final body = raw.substring(tags.last.end).trimLeft();
      final markers = wordTag.allMatches(body).toList();
      final words = <TimedLyricWord>[];
      for (var i = 0; i < markers.length; i++) {
        final marker = markers[i];
        final text = body.substring(marker.end,
          i + 1 < markers.length ? markers[i + 1].start : body.length);
        if (text.isNotEmpty) words.add(TimedLyricWord(text, time(marker)));
      }
      final text = body.replaceAll(wordTag, '');
      if (text.trim().isEmpty) continue;
      for (final tag in tags) {
        lyrics.add(ParsedLyric(text: text, start: time(tag), words: words));
      }
    }
    lyrics.sort((a, b) => a.start.compareTo(b.start));
  }

''' + s[end:]
f.write_text(s, encoding="utf-8")
edit(p, "  bool hasTiming = false;", "  bool hasTiming = false;\n  bool hasWords = false;")
edit(p, "    syncedBuf.writeln('[$min:$sec.$centis] $text');", """    if (line.tokens != null && line.tokens!.isNotEmpty) {
      hasWords = true;
      final enhanced = StringBuffer();
      for (final token in line.tokens!) {
        final t = ms + token.offsetMs;
        final m = (t ~/ 60000).toString().padLeft(2, '0');
        final s = ((t % 60000) ~/ 1000).toString().padLeft(2, '0');
        final f = (t % 1000).toString().padLeft(3, '0');
        enhanced.write('<$m:$s.$f>');
        enhanced.write(token.text);
      }
      syncedBuf.writeln('[$min:$sec.$centis] ' + enhanced.toString());
    } else {
      syncedBuf.writeln('[$min:$sec.$centis] $text');
    }""")
edit(p, "(pluginLyrics.lrc != null && pluginLyrics.lrc!.trim().isNotEmpty)", "(!hasWords && pluginLyrics.lrc != null && pluginLyrics.lrc!.trim().isNotEmpty)")
p = "lib/screens/screen/player_views/fullscreen_lyrics_view.dart"
edit(p, "import 'dart:ui';", "import 'dart:ui';\nimport 'package:streambeats/core/models/lyrics_models.dart' show TimedLyricWord;")
edit(p, "  bool _isSyncMode = false;", "  bool _isSyncMode = false;\n  bool _wordMode = true;")
edit(p, "onInteraction: _onInteraction, isDesktop: isDesktop)", "onInteraction: _onInteraction, isDesktop: isDesktop, wordMode: _wordMode)")
edit(p, "        const Expanded(child: Text('LIRIK'", """        IconButton(tooltip: _wordMode ? 'Mode per kata' : 'Mode per baris', onPressed: () => setState(() => _wordMode = !_wordMode), icon: Icon(_wordMode ? Icons.subtitles_rounded : Icons.format_align_left_rounded, color: Colors.white)),
        const Expanded(child: Text('LIRIK'""")
edit(p, "  final VoidCallback? onInteraction;\n  final bool isDesktop;", "  final VoidCallback? onInteraction;\n  final bool isDesktop;\n  final bool wordMode;")
edit(p, "    this.isDesktop = false,\n    super.key,", "    this.isDesktop = false,\n    this.wordMode = true,\n    super.key,")
edit(p, "    if (oldWidget.lyricOffset != widget.lyricOffset) _forceSyncRecalculation();", "    if (oldWidget.lyricOffset != widget.lyricOffset || oldWidget.state.lyrics != widget.state.lyrics) _forceSyncRecalculation();")
edit(p, "newIndex != _currentIndex && newIndex != -1", "newIndex != _currentIndex", count=2)
edit(p, "    if (lyrics == null || lyrics.isEmpty) return 0;\n    if (currentPosition < lyrics[0].start) return 0;", "    if (lyrics == null || lyrics.isEmpty) return -1;\n    if (currentPosition < lyrics[0].start) return -1;")
edit(p, "                text: lyric.text,", "                text: lyric.text,\n                words: lyric.words,\n                wordMode: widget.wordMode,")
edit(p, "  final String text;\n  final Duration startTime;", "  final String text;\n  final List<TimedLyricWord> words;\n  final bool wordMode;\n  final Duration startTime;")
edit(p, "    required this.text,\n    required this.startTime,", "    required this.text,\n    required this.words,\n    required this.wordMode,\n    required this.startTime,")
# Word highlighting follows the existing player position notifier.
edit(p, "                        final elapsed = currentPosition.inMilliseconds -", """                        if (wordMode) {
                          return _YuuzWordLyricFill(
                            text: text, words: words, start: startTime,
                            end: endTime, position: currentPosition, style: textStyle,
                          );
                        }
                        return Text(text, style: textStyle.copyWith(color: Colors.white));
                        /* final elapsed = currentPosition.inMilliseconds -""")
edit(p, "                          child: child!,\n                        );", "                          child: child!,\n                        ); */")
edit(p, ".throttleTime(const Duration(milliseconds: 200))", ".throttleTime(const Duration(milliseconds: 90), trailing: true)")
edit(p, "        fontSize: isDesktop ? 34 : 28,", "        fontSize: isDesktop ? 36 : 30,")
edit(p, "        height: 1.28);", "        height: 1.24);")
edit(p, "      padding: const EdgeInsets.symmetric(vertical: 16),", "      padding: const EdgeInsets.symmetric(vertical: 14),")
edit(p, "opacity: isActive ? 1.0 : (isPast ? 0.30 : 0.48),", "opacity: isActive ? 1.0 : (isPast ? 0.32 : 0.48),")
edit(p, "state.lyrics.parsedLyrics != null", "state.lyrics.parsedLyrics?.lyrics.isNotEmpty == true")
f = root / p
with f.open("a", encoding="utf-8") as out:
    out.write(r'''

// Reuses the actual player clock. No animation timer, no extra network calls.
class _YuuzWordLyricFill extends StatelessWidget {
  const _YuuzWordLyricFill({required this.text, required this.words,
    required this.start, required this.end, required this.position,
    required this.style});
  final String text;
  final List<TimedLyricWord> words;
  final Duration start, end, position;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final from = start.inMilliseconds;
    final to = end.inMilliseconds;
    final hasExact = words.isNotEmpty &&
        words.map((w) => w.text).join().trim() == text.trim() &&
        List.generate(words.length, (i) => i).every((i) =>
          words[i].start.inMilliseconds >= from &&
          (i == 0 || words[i].start >= words[i-1].start));
    final segments = hasExact ? words.map((w) => w.text).toList()
        : RegExp(r'\S+\s*|\s+').allMatches(text).map((m) => m.group(0)!).toList();
    if (segments.isEmpty) return Text(text, style: style);
    final times = <int>[];
    int lineEnd = to > from ? to : from + 3000;
    if (hasExact) {
      times.addAll(words.map((w) => w.start.inMilliseconds));
      if (lineEnd <= times.last) lineEnd = times.last + 450;
    } else {
      // The source contains only line timing; word positions are an estimate.
      final window = (lineEnd - from).clamp(1, 12000).toInt();
      lineEnd = from + window;
      final weights = segments.map((s) => s.trim().runes.length.clamp(1, 12).toInt()).toList();
      final sum = weights.fold<int>(0, (a,b) => a+b);
      var elapsed = 0;
      for (final weight in weights) {
        times.add(from + (window * elapsed / sum).round());
        elapsed += weight;
      }
    }
    final now = position.inMilliseconds;
    final spans = <TextSpan>[];
    for (var i=0; i<segments.length; i++) {
      final begin = times[i];
      final finish = i+1<times.length ? times[i+1] : lineEnd;
      final length = (finish-begin).clamp(1, 12000).toInt();
      final progress = ((now-begin)/length).clamp(0.0,1.0).toDouble();
      final active = now >= begin && now < finish;
      final color = active
          ? Color.lerp(Colors.white54, const Color(0xFFB6FF00), (progress*2.5).clamp(0.0,1.0).toDouble())!
          : now >= finish ? Colors.white : Colors.white38;
      spans.add(TextSpan(text: segments[i], style: TextStyle(color: color)));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hasExact)
          const Padding(padding: EdgeInsets.only(bottom: 5),
            child: Text('Estimasi per kata', style: TextStyle(
              color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w500))),
        Text.rich(TextSpan(children: spans), style: style, textAlign: TextAlign.start),
      ],
    );
  }
}
''')
# Remove the other external playlist transfer entry point from Library.
p = "lib/screens/screen/library_screen.dart"
f = root / p
s = f.read_text(encoding="utf-8")
end = s.index("            icon: const Icon(FontAwesome.file_import_solid,")
start = s.rfind("          IconButton(", 0, end)
stop = s.index("          ),", end) + len("          ),\n")
if start < 0 or "RoutePaths.importMediaFromPlatforms" not in s[start:stop]:
    raise RuntimeError("Unexpected Library import menu")
s = s[:start] + s[stop:]
for name in ("content_import_cubit", "content_import_state"):
    s = s.replace("import 'package:streambeats/plugins/blocs/import/" + name + ".dart';\n", "")
if "RoutePaths.importMediaFromPlatforms" in s:
    raise RuntimeError("Unexpected transfer menu remains")
f.write_text(s, encoding="utf-8")
# Search concurrently, preserve configured priority as tie-breaker; prefer real word/line timing.
p = "lib/blocs/lyrics/lyrics_cubit.dart"
f = root / p
s = f.read_text(encoding="utf-8")
start = s.index("    for (final pluginId in priority) {")
end = s.index("    emit(LyricsError(track));", start)
s = s[:start] + """    final candidates = await Future.wait(priority.map((pluginId) async {
      try {
        final direct = await _tryGetLyricsByMetadataVariants(
          pluginId: pluginId, profile: profile, track: track,
        ).timeout(const Duration(seconds: 14), onTimeout: () => null);
        if (direct != null && (direct.lyricsPlain.trim().isNotEmpty || direct.parsedLyrics?.lyrics.isNotEmpty == true)) return direct;
        return await _tryGetLyricsViaSearchFallback(
          pluginId: pluginId, profile: profile, track: track,
        ).timeout(const Duration(seconds: 18), onTimeout: () => null);
      } catch (e) {
        log('Lyrics provider failed: $pluginId: $e', name: 'LyricsCubit');
        return null;
      }
    }));
    if (_isStale(requestId) || isClosed) return;
    int score(Lyrics l) {
      final lines = l.parsedLyrics?.lyrics ?? [];
      return lines.any((line) => line.words.isNotEmpty) ? 3 : lines.isNotEmpty ? 2 : l.lyricsPlain.trim().isNotEmpty ? 1 : 0;
    }
    Lyrics? winner;
    for (final candidate in candidates) {
      if (candidate != null && score(candidate) > (winner == null ? 0 : score(winner))) winner = candidate;
    }
    if (winner != null) {
      emit(LyricsLoaded(winner, track));
      _autoSave(winner);
      return;
    }

""" + s[end:]
f.write_text(s, encoding="utf-8")
p = "lib/services/player/recently_played_tracker.dart"
edit(p, "import 'dart:developer';", "import 'dart:developer';\nimport 'package:streambeats/services/yuuz_recap_recorder.dart';")
edit(p, "  Future<void> _onPosition(Duration position) async {\n", """  Future<void> _onPosition(Duration position) async {
    YuuzRecapRecorder.instance.observe(_getCurrentTrack(), position, _engine.playing && _engine.state == EngineState.ready);
""")
edit(p, "    final isPlaying = _engine.playing;", "    final isPlaying = _engine.playing;\n    if (!isPlaying || state != EngineState.ready) YuuzRecapRecorder.instance.reset();")
edit(p, "  Future<void> dispose() async {", "  Future<void> dispose() async {\n    YuuzRecapRecorder.instance.reset();\n    await YuuzRecapRecorder.instance.flush();")
p = "lib/screens/widgets/home_sidebar_drawer.dart"
edit(p, "import 'package:flutter/material.dart';", """import 'package:flutter/material.dart';
import 'package:streambeats/screens/yuuz_v4/recap_view.dart';
import 'package:streambeats/screens/yuuz_v4/listening_tools.dart';
import 'package:streambeats/screens/yuuz_v4/island.dart';""")
edit(p, "                  _buildSectionTitle('FITUR'),", """                  _buildSectionTitle('YUUZ STUDIO'),
                  _buildDrawerItem(label: 'Recap & Streak', icon: Icons.auto_graph_rounded, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzRecapView()));
                  }),
                  _buildDrawerItem(label: 'Mode Ambient', icon: Icons.nightlight_round, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzAmbientView()));
                  }),
                  _buildDrawerItem(label: 'Alarm Musik', icon: Icons.alarm_rounded, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzAlarmView()));
                  }),
                  _buildDrawerItem(label: 'Widget & Lirik Layar Kunci', icon: Icons.widgets_outlined, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzSurfaceSettings()));
                  }),
                  _buildDrawerItem(label: 'Dynamic Island', icon: Icons.picture_in_picture_alt_rounded, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzIslandSettings()));
                  }),
                  const SizedBox(height: 16),
                  _buildSectionTitle('FITUR'),""")
p = "lib/main.dart"
edit(p, "import 'dart:async';", "import 'dart:async';\nimport 'package:streambeats/screens/yuuz_v4/island.dart';")
edit(p, "                          child: child!,", "                          child: YuuzIslandHost(child: child!),")
# Always initialize the lyrics listener, including restored playback.
edit("lib/main.dart", "          create: (context) => LyricsCubit(", "          lazy: false,\n          create: (context) => LyricsCubit(")
p = "lib/blocs/lyrics/lyrics_cubit.dart"
edit(p, "import 'dart:developer';", "import 'dart:developer';\nimport 'package:streambeats/services/yuuz_auto_lyrics.dart';")
edit(p, """    if (priority.isEmpty) {
      emit(LyricsNoPlugin(track));
      return;
    }

""", "")
edit(p, "    final candidates = await Future.wait(priority.map((pluginId) async {", "    final fallbackFuture = YuuzAutoLyrics.fetch(track);\n    final candidates = await Future.wait(priority.map((pluginId) async {")
edit(p, "    Lyrics? winner;", "    Lyrics? winner;")
edit(p, """    if (winner != null) {
      emit(LyricsLoaded(winner, track));""", """    final fallback = await fallbackFuture;
    if (_isStale(requestId) || isClosed) return;
    if (fallback != null && score(fallback) > (winner == null ? 0 : score(winner))) winner = fallback;
    if (winner != null) {
      emit(LyricsLoaded(winner, track));""")
# Preserve chosen plugin ordering while also considering all other loaded lyric providers.
edit(p, "    if (active.isNotEmpty) return active;\n", "")
edit(p, """      return available
          .where((plugin) =>
              plugin.pluginType == PluginType.lyricsProvider &&
              loadedIds.contains(plugin.manifest.id))
          .map((plugin) => plugin.manifest.id)
          .toList();""", """      return <String>{
        ...active,
        ...available.where((plugin) =>
              plugin.pluginType == PluginType.lyricsProvider &&
              loadedIds.contains(plugin.manifest.id)).map((plugin) => plugin.manifest.id),
      }.toList();""")
edit(p, """      log('Failed to enumerate lyrics plugins: $e', name: 'LyricsCubit');
      return [];""", """      log('Failed to enumerate lyrics plugins: $e', name: 'LyricsCubit');
      return active;""")
# Fix cached empty lyrics and a potentially stale initial media item.
edit(p, "    if (cached != null && cached.mediaID == track.id) {", "    if (cached != null && cached.mediaID == track.id && (cached.lyricsPlain.trim().isNotEmpty || cached.parsedLyrics?.lyrics.isNotEmpty == true)) {")
# Sleep timer deadline is managed by TimerBloc.
p = "lib/blocs/timer/timer_bloc.dart"
edit(p, "  StreamSubscription<int>? _tickerSubscription;", """  StreamSubscription<int>? _tickerSubscription;
  DateTime? _deadline;
  void _schedule(int seconds) {
    _tickerSubscription?.cancel();
    _deadline = DateTime.now().add(Duration(seconds: seconds));
    _tickerSubscription = Stream.periodic(const Duration(seconds: 1), (_) {
      final ms = _deadline?.difference(DateTime.now()).inMilliseconds ?? 0;
      return ms > 0 ? (ms / 1000).ceil() : 0;
    }).listen((duration) {
      if (!isClosed) add(_TimerTicked(duration: duration));
    });
  }""")
edit(p, """    _tickerSubscription?.cancel();
    _tickerSubscription =
        _ticker.tick(ticks: event.duration).listen((duration) {
      add(_TimerTicked(duration: duration));
    });""", "    _schedule(event.duration);")
edit(p, """      _tickerSubscription?.pause();
      emit(TimerRunPause(state.duration));""", """      final ms = _deadline?.difference(DateTime.now()).inMilliseconds ?? 0;
      _tickerSubscription?.cancel();
      _deadline = null;
      emit(TimerRunPause(ms > 0 ? (ms / 1000).ceil() : 0));""")
edit(p, "      _tickerSubscription?.resume();", "      _schedule(state.duration);")
edit(p, "    emit(const TimerInitial(_duration));", "    _deadline = null;\n    emit(const TimerInitial(_duration));")
edit(p, "    emit(const TimerRunStopped());", "    _deadline = null;\n    emit(const TimerRunStopped());")
edit(p, "    if (event.duration > 0) {", "    if (state is! TimerRunInProgress) return;\n    if (event.duration > 0) {")
edit(p, "      emit(const TimerRunComplete());", "      _tickerSubscription?.cancel();\n      _deadline = null;\n      emit(const TimerRunComplete());")
edit("lib/screens/screen/home_views/timer_view.dart", "    _timerBlocSubscription = context.read<TimerBloc>().stream.listen((event) {", """    final initial = context.read<TimerBloc>().state;
    parseDuration(initial.duration, (v) => _currentHour = v,
        (v) => _currentMinute = v, (v) => _currentSecond = v);
    _timerBlocSubscription = context.read<TimerBloc>().stream.listen((event) {
      if (!mounted) return;""")
# Native surfaces include an optional fixed-position island.
p = "android/app/src/main/AndroidManifest.xml"
edit(p, '    <uses-permission android:name="android.permission.INTERNET" />', '    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />\n    <uses-permission android:name="com.android.alarm.permission.SET_ALARM" />')
edit(p, 'android:name="com.ryanheise.audioservice.AudioServiceActivity"', 'android:name=".MainActivity"')
edit(p, '        <meta-data\n            android:name="flutterEmbedding"', '''        <receiver android:name=".YuuzMusicWidget" android:exported="false">
            <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE" /></intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/yuuz_music_widget" />
        </receiver>

        <meta-data
            android:name="flutterEmbedding"''')
manifest = (root / p).read_text(encoding="utf-8")
if manifest.count("SYSTEM_ALERT_WINDOW") != 1:
    raise RuntimeError("Expected exactly one island permission")
# Upgrade line-only cached lyrics without discarding usable offline lyrics.
p = "lib/blocs/lyrics/lyrics_cubit.dart"
edit(p, "    if (_isStale(requestId)) return;\n\n    if (cached != null", "    if (_isStale(requestId) || isClosed) return;\n\n    if (cached != null")
edit(p, """      log('Lyrics loaded for ID: ${track.id} [Offline]', name: 'LyricsCubit');
      return;
    }""", """      log('Lyrics loaded for ID: ${track.id} [Offline]', name: 'LyricsCubit');
      if (cached.parsedLyrics?.lyrics.any((line) => line.words.isNotEmpty) == true) return;
    }""")
edit(p, "    Lyrics? winner;", "    Lyrics? winner = cached != null && cached.mediaID == track.id && score(cached) > 0 ? cached : null;")
edit(p, "    if (winner != null) {\n      emit(LyricsLoaded(winner, track));\n      _autoSave(winner);", "    if (winner != null) {\n      emit(LyricsLoaded(winner, track));\n      if (!identical(winner, cached)) _autoSave(winner);")
edit(p, "    final priority = await _loadPriority();\n    if (_isStale(requestId)) return;", "    final priority = await _loadPriority();\n    if (_isStale(requestId) || isClosed) return;")
print("Applied V4 dev.6 / build 19: word-level lyric fill and removed transfer menus")
