# YuuZMusik V4.0.0-dev.1 — preview source overlay

The original V3.3.0 archive remains unchanged. The workflow extracts it, then applies updates/v4/apply.py. Manual workflow dispatch remains the same. No APK is published by this commit. Package ID and signing configuration are preserved.

Implemented source changes (not yet compiled/device-tested):
- Enhanced LRC word timing from provider tokens, per-word/per-line selection and proper fractional timestamp parsing. Concurrent provider requests prioritize timed results; manual source search stays available.
- Local measured playback duration, top songs/artists and daily streak (one minute/day), periods 7/30/365 days. Data begins at this version; no fabricated historical minutes.
- Poster Studio: select up to five recent tracks/current track, choose photo, export/share PNG at 2x/3x resolution. Does not yet include foreground segmentation, video/GIF or audio export.
- Transfer Playlist shortcut to the existing plugin-based importer. Spotify/Apple Music URL support depends on installed compatible importer plugins. No new OAuth or animated artwork integration.
- Opt-in Android overlay prototype: six presets, size, draggable position, live line lyrics, progress and transport controls. No lock-screen overlay or reading other applications; only while app is backgrounded and engine is available. Cover art, custom color picker, persistence across process death and OEM compatibility testing remain unfinished.
- Translation requires a configured licensed translation service; not implemented yet.
- Existing upstream license/credits remain intact.

QA required: run Build YuuZMusik APK on main, then install and test on Android. Confirm old data and audio controls, lyric tokens and cached LRC, playback/seek accounting, PNG export, import plugin behavior, overlay permission and cleanup. Treat this version as a preview, not a stable release.

## V4.0.0-dev.2 (build 15)
- In-app Dynamic Island with cover, tap-to-expand timed lyrics, playback progress, controls, six presets. Reserves layout space, not system overlay. Removed overlay native activity and permission injection.
- Poster Studio: five floating draggable cards, photo background, blur/darkness/glow, three card styles and four palettes, random design, 9:16/1:1/16:9, PNG 720/1080 px width and animated silent GIF 320/480 px width at 4 fps, 8/10/15 seconds. Share sheet saves/shares.
- MP4, audio, video background and automatic foreground segmentation are not implemented. Device testing remains necessary.
