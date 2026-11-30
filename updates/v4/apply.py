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
edit("pubspec.yaml", "version: 3.3.0+13", "version: 4.0.0-dev.2+15")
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
edit(p, "                text: lyric.text,", "                text: lyric.text,\n                words: widget.wordMode ? lyric.words : const [],")
edit(p, "  final String text;\n  final Duration startTime;", "  final String text;\n  final List<TimedLyricWord> words;\n  final Duration startTime;")
edit(p, "    required this.text,\n    required this.startTime,", "    required this.text,\n    required this.words,\n    required this.startTime,")
edit(p, "                        final elapsed = currentPosition.inMilliseconds -", """                        if (words.isNotEmpty) {
                          return Text.rich(TextSpan(children: [
                            for (final word in words)
                              TextSpan(text: word.text, style: TextStyle(
                                color: currentPosition >= word.start ? const Color(0xFFB6FF00) : Colors.white54,
                              )),
                          ]), style: textStyle);
                        }
                        // Line-only sources are highlighted as a whole; no invented word timing.
                        return Text(text, style: textStyle.copyWith(color: const Color(0xFFB6FF00)));
                        /* final elapsed = currentPosition.inMilliseconds -""")
edit(p, "                          child: child!,\n                        );", "                          child: child!,\n                        ); */")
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
import 'package:streambeats/core/constants/route_paths.dart';
import 'package:streambeats/screens/yuuz_v4/recap_view.dart';
import 'package:streambeats/screens/yuuz_v4/poster_view.dart';
import 'package:streambeats/screens/yuuz_v4/island.dart';""")
edit(p, "                  _buildSectionTitle('FITUR'),", """                  _buildSectionTitle('YUUZ STUDIO'),
                  _buildDrawerItem(label: 'Recap & Streak', icon: Icons.auto_graph_rounded, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzRecapView()));
                  }),
                  _buildDrawerItem(label: 'Poster Studio', icon: Icons.photo_library_outlined, onTap: () {
                    final nav = Navigator.of(context); nav.pop();
                    nav.push(MaterialPageRoute(builder: (_) => const YuuzPosterView()));
                  }),
                  _buildDrawerItem(label: 'Transfer Playlist', icon: Icons.playlist_add_rounded, onTap: () {
                    final router = GoRouter.of(context); Navigator.pop(context);
                    router.pushNamed(RoutePaths.importMediaFromPlatforms);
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
# The new Island is Flutter-only; keep the original audio activity.
edit("pubspec.yaml", "  cached_network_image: ^3.4.1\n", "  cached_network_image: ^3.4.1\n  image: 4.8.0\n")
manifest = (root / "android/app/src/main/AndroidManifest.xml").read_text(encoding="utf-8")
if "SYSTEM_ALERT_WINDOW" in manifest:
    raise RuntimeError("Unexpected system overlay permission in base manifest")
print("Applied YuuZ V4 dev.2: in-app island and poster studio")
