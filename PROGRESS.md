# Pixie project progress

Last updated 2026-12-23 · Android only · Flutter · Baseline commit `4dc8fba`

Read this alongside [AGENTS.md](../AGENTS.md) at the start of each session. Check the working tree for newer changes. The phase table describes the current state. The log records how it changed.

## Current phases

| Phase | Status | What works | Remaining work |
| --- | --- | --- | --- |
| 1. Local playback | Implemented | Audio permission, local playback, pause, resume, seek and recovery from empty or unreadable libraries | Confirm audible offline playback and permission recovery on a phone. |
| 2. Library and queue | Implemented | MediaStore discovery, saved filters, deduplication, automatic updates, manual indexing of Music and Download, previous, next and automatic advance | Check removable storage and changes to a large real library. |
| 3. Background playback | Implemented | Shared queue and media session, foreground service, notification controls and reopening Now Playing without duplicating the player | Check physical headsets, interruptions and secured lock screens. |
| 4. Pixel interface | Implemented | Startup screen, Home, All Songs, Downloads, search, favorites, listening history, playlists, Up next, song actions, filters, mini player and expanded player | Check compact rows, large text and scrolling on Android 13 hardware. |
| 5. Release verification | A70 manual pass reported | Emulator release checks, simulated library benchmarks, measured rendering improvements and a user-reported manual pass on the optimized Itel A70 build | Record remaining performance measurements and device checks. |
| 6. Library and playback enhancements | Implemented | Album, artist and folder browsing, saved sorting, paused session restoration, sleep timer, playlist ordering and custom covers | Verify Android image picking and restoration across process restarts on a phone. |
| 7. YouTube to MP3 | In progress | Downloads form, single on-device conversion job, Android decoding and MP3 encoding | Resolve live stream availability and verify a playable saved MP3 on Android. |

Implemented means the feature is in the project. Physical verification remains open wherever listed. See [release measurements](PHASE5.md) and [Flutter tests](test/widget_test.dart) for evidence.

## Next checks

- [ ] Verify a permitted public video on Android, cancellation, offline recovery, local playback during conversion and A70 scrolling under load. Confirm Music/Pixie indexing and that a saved file plays offline.

- [x] Capture the Itel A70 (Android 13) scrolling baseline with the real library, including first and repeat gestures with playback paused and playing. Compare Flutter renderer timings and record device details, frame counts and PSS in [PHASE5.md](PHASE5.md#itel-a70-scrolling--2026-12-23).
- [x] Compare shared raster landscapes and cached icon paths on the A70 with automated drags and flings.
- [x] User reported that the manual checks on the optimized Itel A70 build worked fine. Individual case results were not supplied.
- [ ] Measure artwork mix and thumbnail reads. Repeat scrolling and playback checks on another Android device if available.
- [ ] Compare startup, refresh and prolonged playback battery use on the same physical device and library.
- [ ] Test storage permissions, short songs, recordings, ringtones, removable storage and two consecutive refreshes after adding and removing files. Check playback continuity and duplicates.
- [ ] Start a local MP3 in airplane mode. Switch apps and lock the phone. Check pause, resume and track changes from the notification, secured lock screen and Bluetooth headset. Test disconnection and interruptions. Reopen Pixie and confirm one player, the correct song and position.
- [ ] Check large text, missing artwork, playlist covers and paused session restoration with unavailable tracks.
- [ ] After changes, run `flutter analyze`, `flutter test`, `flutter build apk --release` and `./tool/check_playback_resources.ps1` from this directory.

## Deferred

- **Final distribution stage.** Set up private-key release signing when Pixie is ready for distribution. Android uses the signing key to verify app updates. Store the private key in a protected keystore, sign the distribution build, and repeat the core device checks on that exact APK. Current development and personal testing use the existing debug-signed APK.

Local video conversion and additional download sources remain deferred.

## Update log

Newest first. The initial history summarizes Git commits, project notes and recorded checks. Historical test counts apply only to the recorded runs.

| Date | Phase or area | Update and evidence |
| --- | --- | --- |
| 2026-12-23 | 7 · Android packaging | Universal test release built at 59,322,663 bytes, up 4,256,874 bytes. Confirmed libmp3lame.so for all three ABIs and all five playback icons. ADB listed no physical phone. Android conversion and performance verification remain open. |
| 2026-12-23 | 7 · On-device conversion | User chose a small encoder with no separate server. [Downloads](lib/pages/downloads.dart) starts network work on submission and uses a background isolate, [Android MediaCodec](android/app/src/main/kotlin/com/example/prototype/Mp3Files.kt) and LAME. Analysis and 42 tests passed, including invalid input during playback and the 5,000-track regression. A desktop probe retrieved public video metadata but failed to resolve a playable stream. End-to-end conversion and A70 performance during encoding remain unverified. |
| 2026-12-23 | Final distribution | The user deferred private-key signing and verification of the signed APK to the final distribution stage. Removed signing from the active checklist. |
| 2026-12-23 | 5 · Manual verification | The user reported that the manual tests in the release-verification plan worked fine on the optimized Itel A70 APK. Recorded as an overall pass. This report does not include case-by-case results, additional device coverage or new performance measurements. |
| 2026-12-23 | 5 · Optimized APK | Universal release built at 55,065,789 bytes with the project debug key. All five playback resources passed the APK check. Installed in place on the A70 and verified its SHA-256 against the build. Timings used profile builds. |
| 2026-12-23 | 5 · Pixel rendering | [Pixel art](lib/pages/pixel_art.dart) caches three 56 × 56 images and one path per icon. Same A70 profile gestures and default renderer. Repeat playback drag raster median was 158.27 ms originally, 28.42 ms with shared covers and 11.47 ms with both changes (p95 15.81 ms, 5/130 above 16.67 ms). Playback fling median 16.32 ms, 23/77 above budget. Paused first drag, repeat drag and fling medians were 16.07, 11.67 and 10.75 ms. PSS snapshot 137,754 KiB. Analysis and all 42 tests passed, including 5,000 songs and 200 playlists. Physical finger scrolling and sustained playback remain open. |
| 2026-12-23 | 5 · Itel A70 device profile | Connected the Android 13 phone over USB. Pixie showed 38 of 47 tracks at 60 Hz. During repeat drags while playing, raster median fell from 158.27 ms with Impeller OpenGLES to 85.56 ms with temporary Skia. Every sampled raster frame in both runs exceeded 16.67 ms. The original release APK was restored in place and matched its saved SHA-256. No app source changes retained. Finger scrolling, thumbnail counts, artwork mix and other devices remain untested. See [the device measurements](PHASE5.md#itel-a70-scrolling--2026-12-23). |
| 2026-12-23 | 5 · Itel A70 scrolling audit | Reviewed the Android 13 lag report. [Song covers](lib/pages/pixel_art.dart) defer new loads in each row, [artwork refresh](lib/pages/home.dart) clears the full thumbnail cache, and fallback landscapes replay vector drawing commands. These are profiling candidates. The current universal release APK is 54,983,869 bytes, with 53,687,004 bytes in native libraries across three ABIs and 200,734 bytes in Flutter assets. The debug APK is 236,159,215 bytes. `flutter analyze --no-pub` and all 42 Flutter tests passed, including 5,000 songs and 200 playlists, queue continuity through refreshes and the thumbnail request bound. All five required playback drawables were present in the existing release APK. ADB listed no devices, so physical frame times, memory, and playback during scrolling remain unmeasured. Assessment only. |
| 2026-12-23 | Project tracking | Added this shared tracker and linked it from AGENTS.md. Reviewed Git history, tests and release notes. Documentation only. |
| 2026-12-23 | 4–6 · `4dc8fba` | Added browsing, sorting, session checkpoints, sleep timer and playlist covers. On a 412 × 900 test surface with 5,000 songs and 200 playlists, visible song menus increased from 10 to 13 and initial playlist tile builds fell from 200 to 5. Physical frame times remain unknown. |
| 2026-12-23 | 5 · `4dc8fba` | Preserved notification drawables to fix a release playback crash. Two unchanged scans produced zero queue notifications, down from two. Analysis and 36 tests passed in the recorded run. API 37 emulator checks covered airplane mode, screen-off controls and notification reopening. No clear startup or memory gain. See [PHASE5.md](PHASE5.md). |
| 2026-12-23 | 2–4 · `5585577` | Refined library refresh, notification navigation, playlist and queue management, filters and shared styling. |
| 2026-12-22 | 4 · `9be5e70` | Added expanded Now Playing with shared playback, artwork, seeking, shuffle and repeat. |
| 2026-12-22 | 4 · `16f082f` | Added playlist creation and song membership actions. |
| 2026-12-22 | 4 · `388f459`, `b185b4a` | Split Home, All Songs and Downloads. Added startup artwork during initialization and kept later refreshes on screen. |
| 2026-12-22 | 4 · `547c8a5` | Added the themed library, favorites, search and play history. Most Played counts qualifying listening time once per session. |
| 2026-12-22 | Android and branding · `f03d8b2` | Removed unused targets and dependencies. Kept Pixie headphones and favicon assets. The enlarged transparent launcher PNG appeared on a launcher-supplied white circle in the emulator. |
| 2026-12-22 | 1–3 · `bc79d8f`, `fb55281` | Early playback and testing milestones. The project roadmap records offline controls, library filtering, queue and background playback checks on the API 37 emulator. |
| 2026-08-22 | Foundation · `25cb347`, `956448f` | Initial Flutter prototype and README. |

## Updating this file

Before handing off, reread the latest version to preserve concurrent edits. Update the date, affected phase and checklist. Add a row above the newest entry for each meaningful change, decision, test result or blocker. Include the date, phase, outcome, evidence and remaining limitations. Use a commit ID when available or link the changed files. Record an unfinished task with its next action so another session can resume it. Keep deferred ideas separate until approved.
