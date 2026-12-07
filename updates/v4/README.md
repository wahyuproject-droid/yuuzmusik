# YuuZMusik V4.0.0-dev.3 (build 16)

Changes relative to dev.2:
- Removed Poster Studio and its GIF dependency. Kept in-app Dynamic Island and Recap.
- Lyrics automatically fetch on track change. Active providers are searched concurrently; LRCLIB metadata lookup is a fallback. No manual source selection required. A match is not guaranteed for all tracks; word sync depends on provider timing.
- New ambient listening screen: clock, artwork, dark/cover backdrop, current synchronized lyric, progress, playback controls.
- Android home widget with title/artist, lyric, launcher icon and media buttons. Pin via supported launcher or add manually. Live refresh while the app/player process is running.
- Opt-in silent public lock-screen lyrics notification, subject to notification permission and OEM lock-screen policy. No SYSTEM_ALERT_WINDOW permission.
- Alarm uses Android Clock intent with user-selected time and optional local audio document URI. Confirm in Clock; custom tone support varies. No stream alarm or forced foreground launch.
- Existing sleep timer now tracks a deadline and restores display on reopen. Timers may be delayed if Android suspends/kills the process.
- Original package ID and signing configuration unchanged. No new signing key; prior CI logs indicate debug signing, so upgrade compatibility is not guaranteed.
- Source changes require CI and device tests. No claim of bug-free operation. Test widget media buttons, notification visibility, alarm confirmation, timer pause/resume, lyrics without plugins and ambient mode.

## dev.4 / build 17
Optional fixed top-center Android island, no drag, tap to expand lyrics and media controls. Explicit overlay permission required; hides on resume and lock screen. OEM placement and background process limitations apply. Device testing pending.

## dev.5 / build 18
- Island only outside the app; lyrics/notification/widget sync host retained. Compact black 176x44dp capsule and expanded up to 320x136dp at standard size, fixed top center, animated width/height and fade, white progress, native media icons and animated waveform. Explicit permission remains necessary. Android device verification pending.
- Six-page recap story with auto-advance, swipe/tap navigation, pause, yearly/7-day/30-day filter, actual durations, artwork, top song/artist, top 5 and current streak. New logs include artwork and observed session IDs; session counts mean at least 30 seconds of measured listening, not exact playback counts. Legacy logs retain duration but have no historical session counts. Missing artwork uses history or a placeholder.

## dev.7 / build 20
- Dynamic Island: six persistent presets, gradient backgrounds in actual Android overlay, compact/expanded demo preview, elapsed and remaining time, wider rounded expanded card. Existing overlay permission only; no accessibility service added. Preview uses sample data.
- Recap: redesigned pink-purple top-five story with ranked artwork and actual measured listening duration. Other stories, filters and pause/swipe retained.
- Existing package identifier and signing retained. Build and device verification required; prior debug signing can prevent installing over an existing APK.
