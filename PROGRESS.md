# Pixie project progress

Last updated 2026-12-29 · Android only · Flutter · Baseline commit `ca23cb5`

Read this alongside [AGENTS.md](../AGENTS.md) at the start of each session. Check the working tree for newer changes. The phase table describes the current state. The log records how it changed.

## Current phases

| Phase | Status | What works | Remaining work |
| --- | --- | --- | --- |
| 1. Local playback | Implemented | Audio permission, local playback, pause, resume, seek and recovery from empty or unreadable libraries | Confirm audible offline playback and permission recovery on a phone. |
| 2. Library and queue | Implemented | MediaStore discovery, saved filters, deduplication, automatic updates, manual indexing of Music and Download, previous, next and automatic advance | Check removable storage and changes to a large real library. |
| 3. Background playback | Implemented | Shared queue and media session, foreground service, notification controls and reopening Now Playing without duplicating the player | Check physical headsets, interruptions and secured lock screens. |
| 4. Pixel interface | Compact release checked | Middle shortening by measured width, full title semantics, named seek and expand actions, scalable transport | Listen to TalkBack and confirm reading order on a physical phone with real artwork. |
| 5. Release verification | Private signing verified | APK certificate, packaged resources, 5,000-track comparison, phone playback sample and signed emulator checks | Check extended battery use, Bluetooth, notifications and physical lock-screen behavior on a clean device. |
| 6. Library and playback enhancements | Implemented | Album, artist and folder browsing, saved sorting, paused session restoration, sleep timer, playlist ordering and custom covers | Verify Android image picking and restoration across process restarts on a phone. |
| 7. YouTube to MP3 | Offline submission verified | Offline, interrupted connection and storage errors support retries. Packaged constructor retained. | Repeat a permitted online conversion, fallback and real low-space handling on the signed build. |

Implemented means the feature is in the project. Physical verification remains open wherever listed. See [release measurements](PHASE5.md) and [Flutter tests](test/widget_test.dart) for evidence.

## Next checks

- [ ] Back up the signing identity securely outside this checkout. Decide the permanent Android application ID before public distribution. Plan data migration for existing development installs.
- [ ] Check the signed APK on a clean physical device with embedded artwork and TalkBack speech. Check long listening with the screen off, battery discharge off USB, a secured lock screen, a headset and interruptions.
- [ ] Check recovery on a permitted online conversion after reconnecting, insufficient storage, timeout and cancellation. Repeat the warm and cold scrolling comparison with a large real collection and mixed covers.

### Android downloader

- [ ] Force a fallback lookup and a four-minute lookup timeout. Check cancellation and retry in each stage.

- [x] Verify the A70 release unpacks the downloader. Run [the constructor check](tool/check_downloader_release.ps1) after release builds.

- [x] Reproduce the original 403 and verify the same video through conversion and offline playback on the debug emulator.
- [x] Convert Sintel and Big Buck Bunny on the A70 across two release builds. Cancel during audio lookup.
- [ ] Repeat the full radio URL on the A70 release. Check cancellation during setup and transfer, low space, offline recovery and audible playback.
- [ ] Compare startup, memory, battery and frame timings during a live transfer and encoding against PHASE5.md. Earlier controlled A70 results used the previous downloader.

- [x] Verify a permitted public trailer on the Android 17 emulator, Music/Pixie indexing and offline playback.
- [x] Exercise transfers with controlled full, short, interrupted, denied and rate-limited responses. Check resume offsets, cancellation and cleanup.
- [x] Check progress, output indexing and local playback on the A70. Compare library scrolling with playback during a controlled transfer and encode.
- [ ] Verify a longer authorized YouTube source on the production build. Test offline recovery, insufficient storage and audible output on hardware.

- [x] Capture the Itel A70 (Android 13) scrolling baseline with the real library, including first and repeat gestures with playback paused and playing. Compare Flutter renderer timings and record device details, frame counts and PSS in [PHASE5.md](PHASE5.md#itel-a70-scrolling--2026-12-23).
- [x] Compare shared raster landscapes and cached icon paths on the A70 with automated drags and flings.
- [x] User reported that the manual checks on the optimized Itel A70 build worked fine. Individual case results were not supplied.
- [ ] Measure artwork mix and thumbnail reads. Repeat scrolling and playback checks on another Android device if available.
- [ ] Compare startup, refresh and prolonged playback battery use on the same physical device and library.
- [ ] Test storage permissions, short songs, recordings, ringtones, removable storage and two consecutive refreshes after adding and removing files. Check playback continuity and duplicates.
- [ ] Start a local MP3 in airplane mode. Switch apps and lock the phone. Check pause, resume and track changes from the notification, secured lock screen and Bluetooth headset. Test disconnection and interruptions. Reopen Pixie and confirm one player, the correct song and position.
- [ ] Check large text, missing artwork, playlist covers and paused session restoration with unavailable tracks.
- [x] Run Flutter analysis, tests, release assembly, signing comparison, playback resource and downloader checks for this update.

## Deferred

Public distribution remains deferred. Release signing is configured. Personal installs signed with the previous development key cannot receive an in-place update signed by the release key.

Local video conversion and additional download sources remain deferred.

## Update log

### 2026-12-29 — Title performance, accessibility and signed release

- Replaced repeated binary search layouts with one natural title measurement, a width estimate and grapheme-safe corrections. Kept the bounded cache, full semantics and compact rows. The [A70 comparison](PHASE5.md) recorded 334 to 130 text layouts for 5,000 long titles and 255 to 119 for 43 real tracks. First-scroll UI p95 moved from 12.32 to 9.73 ms and 15.13 to 10.93 ms respectively. Raster timing varied. Thumbnail hits were zero on the physical library. An isolated muted run continued in the background for five minutes on USB. Removed the test package, leaving the existing phone installation intact.
- Gave both seek bars a 48 dp target, playback position label and elapsed/total value. Named the compact player's expand action. Tested a 320 × 600 viewport with 1.5× text, combining marks, Japanese, Arabic, Hindi and a joined emoji. Tested TalkBack semantics and Android target sizes on the list, expanded and mini player.
- Reproduced the misleading unavailable-video message in airplane mode on the first signed build. Only a submitted conversion checks Android network state before storage preparation. Offline submissions immediately show a connection message, preserve the link and allow retry. Errors during transfer and storage failures retain their specific recovery steps. An initially failing regression now covers repeat submission without network use. Existing tests cover interrupted ranges, cancellation and timeout behavior. No public media was downloaded during this pass.
- Created the first Pixie distribution key outside version control in a restricted per-user directory. Release builds use that identity and require the keystore and password. See [signing instructions](README.md#android-release-signing) and the release key convention in the root AGENTS.md. Keep the release identity backed up privately. Debug signing remains separate. The existing package ID is `com.example.prototype` and the version is 1.0.0+1. The installed development APK cannot accept a differently signed update. No changes were made to its data.
- Final universal APK, 71,086,344 bytes, SHA-256 `44d10bb15035c8097a5749dc35d071afdf5ab6d17bd7fe5172d79ee1bf5f1d66`. Flutter analysis passed, all 64 tests passed and release assembly completed. Verified one v2 signer matching the local public certificate, the five notification/transport resources and the downloader reflection constructor. The exact release installed over the earlier privately signed build only in a read-only API 37 emulator overlay. The installed and local hashes matched.
- With airplane mode, 320 × 600 and 1.5× system text, confirmed paused restoration at 1:12 after the update, offline rejection on the Downloads form with the typed link preserved, and recovery of all seven tracks after revoking and allowing audio access. Two refreshes during playback retained seven tracks and advancing playback. Retried the offline form and verified that the same URL remained in the field. Reviewed the 320 × 600 stacked player, seek bar and Downloads form. TalkBack bound in the emulator. The Android accessibility tree on this release showed the full mixed-script title, named actions and playback position. An offline fixture advanced from 18.924 to 22.879 seconds through a screen-off resume and pause. Reopening showed a single session and restored the paused position. The release allowed recovery through the permission dialog and the library returned to seven tracks. The earlier signed build also passed next, previous, pause, resume, screen-off progress, cover and fallback image inspection, and paused position restoration across a force stop. Two local test MP3s used generated tones and one embedded app logo. Closed the disposable emulator.
- Open verification includes human listening and TalkBack speech, Bluetooth and headset interruption behavior, actual battery discharge, a large physical library with varied covers, network fallback and low real storage. The physical measurements use isolated instrumented builds. The exact signed release ran on the emulator only.


### 2026-12-28 — Phone layout, typography and scrolling

- Kept the pixel display font on headings, buttons and tabs. Bundled Jersey10 for metadata, forms and messages with its OFL license and system fallback. Applied shared styles to the library, players, filters, actions, menus, dialogs, navigation and Downloads. Darkened the gradient behind light text.
- Kept standard rows at 54 logical pixels. Long library names keep their beginning and ending, including version labels, with full accessible text. Fixed the clipped app name at 320 × 600 and 1.5× text. Home shows two favorites with one column and four with two. Record and player art adapt to height and text scale. Transport buttons stack below the mini player details on narrow layouts.
- Reviewed code, dependencies and bundled assets. Removed redundant sizing and repeated fallback artwork work. Title layout runs for mounted rows and reuses up to 128 labels. Preserved design sources, dynamic notification resources and conversion dependencies. No unused package or production asset was confirmed safe to drop.
- Flutter analysis passed and 62 tests passed with bundled fonts loaded for widget checks. Covered title shortening and full semantics, 320 × 600 at 1.5× text, stacked controls, favorites reflow and access to the full list. Reviewed Flutter renders of Home, All Songs, compact and expanded playback. A separate measurement at 412 × 900 with 5,000 tracks and 200 playlists counted 13 hit-testable menus, 54-pixel rows and six playlist tiles on entry. Deep jumps, scroll retention and no track row rebuilds on download progress passed.
- The [phone comparison](PHASE5.md) used 5,000 simulated long names on an Android 13 A70 with an isolated package. Repeat raster times varied. The first scroll showed increased UI work. Installed Pixie was left in place and the temporary package was removed. Real library scrolling, battery use, listening, secured lock screen, physical Bluetooth, TalkBack, downloads and long playback on the updated release remain open.
- The universal Android release passed playback resources, downloader shrinker and APK v2 signature checks. It uses the existing development signing key. Size changed from 71,033,412 to 71,084,148 bytes (+50,736 bytes). The new font and license account for 29,039 compressed bytes. The distribution signing and phone checks remained pending at that point.


### 2026-12-28 — Restored Downloads on the A70

The installed APK matched the December 23 app-profile.apk by SHA-256 (BB5E6179…70CD2C). Its ARM64 binary contained Coming soon. All three ABIs of the December 28 release from feature/mp3-converter contained Convert to MP3 and Finding audio. The constructor and playback resource checks passed. Updated in place with adb install -r. The installed SHA-256 matched the release (92D984451AA95B5E1CC5B273F2F3B6ECECBD2991F148E292860A5643438B11B0). Opened Downloads and verified Paste link, Convert to MP3 and the revised footer. Four MP3s were present in Music/Pixie. Android recorded a fresh install at 22:16:53 before the 22:19:21 update. Prior private state recovery and a new conversion were unverified.

### 2026-12-28 — Downloads footer

Removed the permission reminder and its spacing when Downloads is idle. The keep-open hint appears during conversion. All 61 tests in downloads_test.dart and widget_test.dart passed, including the large library case. Device layout verification is pending.

### 2026-12-28 — Finding audio on the A70

Both runs saved MP3s in Music/Pixie. Android indexed each at 323,526 ms and 5,176,423 bytes. The updated release finished by 21:55:52 and left the second file with a (1) suffix.

Reproduced the static lookup screen on WP6NWLn02rw. QuickJS used 68 CPU seconds in one 69-second observation and the original build eventually completed. Try yt-dlp's visionOS client without JavaScript first, fall back once on eligible lookup errors, and request process cancellation after four minutes if still looking up audio. Reuse the progress poll to show elapsed seconds and a separate fallback message.

Analysis and 61 Flutter tests passed including lookup status and large library coverage. Both release checks passed. Installed APK SHA-256 matched 20E9C3141C0F10579D6EE61D8163218A183D274F51E8EFCA6D9469ACE5804755. The same link submitted at 21:54:03 reached stereo decoding at 21:54:26. No physical frame timing, audible playback, forced fallback or timeout verification.

### 2026-12-28 — Itel A70 release crash

On the first patched Android 13 release, Sintel completed (52,323 ms, 837,171 bytes). Cancelling Big Buck Bunny during lookup stopped the worker without publishing a partial file. Retrying selected six-channel AAC at 48 kHz and failed the mono/stereo decoder check. PID 8990 survived all three operations.

The final release prefers AAC format 140 and filters known surround streams from fallback formats. Both build checks passed again. Installed and local APK SHA-256 matched D78D6235DED0BAD2A0F8CC6BBB68E7EAE681A43B1F3F44D69F1CEC34C308815B. Big Buck Bunny decoded as stereo and saved under Music/Pixie in PID 11524. MediaStore indexed both as audio/mpeg, including 596,584 ms and 9,545,350 bytes for Big Buck Bunny. Lookup took roughly two minutes and encoding about 2.5 minutes. Both files remain on the phone. No listening check, radio URL, offline recovery, low storage, fallback stream or frame timing test. Sintel and cancellation were not rerun after the format change.

Three AndroidRuntime failures at 07:32–07:33 showed ExceptionInInitializerError during YoutubeDL.init. The previous release mapping identified j3 as AsiExtraField and vo as ExtraFieldUtils. R8 now retains the public no-argument constructors used reflectively by Commons Compress. The worker catches LinkageError and reports failure to Flutter. Added a release seeds check for AsiExtraField.

Flutter analysis passed and all 60 tests passed including the 5,000-track case. Built the release using the project build directory for Java temporary files after a Windows access error. Installed in place on the A70. The R8 constructor check and all five playback resource checks passed.

### 2026-12-28 — Android yt-dlp integration and APK verification

Flutter analysis reported no issues and all 60 tests passed. The expanded 5,000-song, 200-playlist widget test switched through Downloads, then sent ten offline notifications through the conversion controller at 300 ms intervals. Track 300 retained its text widget and scroll offset. A fling moved the list with fewer than 40 song menus mounted. This tests rebuild isolation, not native download frame times.

The December 27 implementation uses youtubedl-android 0.18.1, Python 3.12.11, QuickJS and checksum-pinned yt-dlp 2026.12.12 with EJS 0.9.0. Submission starts one background worker. Python ran at nice 10 and private no-backup storage measured 52 MiB after setup. Progress polling runs at most once per 300 ms and skips active scrolling. The MediaCodec and LAME path still yields during gestures. The old Dart transfer code remains outside the active path.

On the Android 17 x86_64 debug emulator, the first submission for TWfvolD1z3w failed. Separate probes saw SSL record errors and HTTP 403. A second submission in Pixie downloaded 4,771,497 bytes. Switched tabs and issued scroll gestures while encoding. Music/Pixie received one 4,717,504-byte MP3, MediaStore reported 294,844 ms, All Songs showed 6 of 6 and the job cache was gone. With airplane mode on and Wi-Fi off the session played to 22,099 ms. No audible check. The final release adds an expected-size check and clearer setup and error messages after that debug run.

Verified the 71,024,308-byte universal release APK (previously 56,717,691 bytes), v2 signature, five playback icons, Python and QuickJS for ARM64, ARMv7 and x86_64, and the full bundled extractor hash against Gradle. APK SHA-256 was 76BC491178152D7D665C6A45EB6061D40F1AFC80308AA754DD0FC7065EA9963F. This personal test build uses the existing debug signing key. No phone was attached. Release runtime, A70 scrolling frame times and sustained resource use remain unverified.

### 2026-12-27 — Standalone alternative succeeded on desktop

Temporary desktop yt-dlp 2026.12.12 with yt-dlp-ejs 0.9.0 and Node 24.24.0 returned exit code 0 for TWfvolD1z3w. Repeated with the full radio URL and playlist processing disabled. Format 140 completed with 4,771,497 bytes and an MP4 ftyp/dash header. Streamed to memory and discarded. No account cookies or server used. Android wrapper and JavaScript runtime compatibility remain unverified. ADB listed no devices. No MP3 encoding, playback, app changes or release build in this trial.

### 2026-12-27 — Reported radio link still denied

Desktop resolution of TWfvolD1z3w returned the expected title and four audio entries. Transfer ended in HTTP 403. Smaller ranges (512 and 128 KiB) reached partial progress only. Alternative library client profiles failed to resolve usable audio or returned 403. Reverted experiments and removed temporary data. Added radio URL parsing coverage. All 18 Downloads tests passed. Phase 7 remains blocked for this video. No new APK or on-device verification.

### 2026-12-27 — Alternate audio URLs after HTTP 403

The first denied transfer previously aborted selection before encoding. Pixie now tries up to three distinct audio URLs from the playable response, clearing partial files and resetting progress. HTTP 401 and 429 still stop immediately. Analysis passed, all 60 tests passed including Android fallback and the large library, and the release APK built with all five playback icons verified via SDK aapt2.

Desktop live checks downloaded 846,744 bytes for Sintel (HOfdboHvshg). Big Buck Bunny (aqz-KE-bpKQ) returned 403 even with alternatives. Matching the metadata user agent and separately preferring smaller streams also failed and were discarded. No ADB device was attached. The user's URL, Android conversion and playback were untested in this run.

### 2026-12-27 — Bounded Android media ranges

The Android YouTube client now downloads media with bounded byte-range requests, splitting long sources into ranges and resuming an interrupted range only when a strong ETag confirms the representation. Existing non-Android range behavior is unchanged. Added regressions for a cut range and a transfer crossing the range limit. `flutter test test\downloads_test.dart` and `flutter analyze` passed. Live YouTube verification of a long permitted source remains open.

### 2026-12-27 — A70 responsiveness and final APK

The encoder now yields between PCM chunks while the library is scrolling. A time limit lets it resume if a tab switch removes the list during a gesture. With local playback active and a controlled AAC conversion, the [A70 scrolling runs](PHASE5.md#itel-a70-during-conversion--2026-12-27) recorded 90 of 396 raster frames above 16.67 ms before this adjustment and 13 of 620 afterward. The transfer sample still had 17 of 203 above budget. Cancelling during encoding after 10% cleared the cache and published no extra track. Both cancellation paths and the interrupted transfer used an instrumented release with a controlled source. The tests used silence and synthetic noise, so audio quality and audible gaps remain unverified.

Flutter analysis found no issues. All 55 tests passed, including the [Downloads suite](test/downloads_test.dart) and 5,000-track regression. Built the universal release from lib/main.dart, verified five playback icons and checked all three native app libraries for test markers. Updated Pixie in place and confirmed that the installed APK matched the 56,717,691-byte release by SHA-256. Phone launch, a blank Downloads field and validation of an empty submission passed. Removed the test-only tracks, temporary source and USB port mapping. The supplied URL identified a commercial music video, so the live test still needs a permitted speech-only upload. The earlier live 403 remains unverified on the new transfer path. Private release signing remains deferred.

### 2026-12-27 — Transfer recovery and A70 conversion

Changed [audio transfer](lib/youtube_audio.dart) to stream to disk, check the expected length, and retry temporary failures twice. Resume requires a strong ETag and a matching byte range. A changed file starts from zero. HTTP 403 and 429 stop the transfer. [Downloads](lib/pages/downloads.dart) estimates required space, handles cancellation before publishing, limits UI progress updates and releases the input before saving. [Android decoding](android/app/src/main/kotlin/com/example/prototype/Mp3Files.kt) reuses PCM storage. The first A70 test exposed an alignment error with a typed view of platform-channel bytes. Added an unaligned-buffer regression and verified the fix on the phone.

Used a temporary instrumented ARM64 release on the Itel A70 (Android 13). A local test source supplied silent WAV and synthetic AAC data. The resolver was replaced in the test entry point only. Six minutes of WAV resumed at byte 1,048,620 and saved in Music/Pixie. A second save preserved the original. Cancelling a transfer at about 30% cleared the temporary directory within 20 ms and left both complete files intact. A controlled 12-minute AAC response resumed at byte 1,048,576, downloaded in about 12 seconds, encoded in 163 seconds and saved in 0.36 seconds. MediaStore reported 720,065 ms and 11,521,043 bytes. Local playback remained active during the sampled swipes. No live YouTube media was fetched in this run. A longer permitted live transfer and low-storage hardware checks remain open.

### 2026-12-24 — Downloads readiness review

Reviewed the updated README at `388b52c` against the Dart transfer and conversion code, Android publishing code, tests and previous emulator results. The recorded longer transfer stopped before encoding. Automated Downloads tests cover link and format parsing. The next checks above cover transfer failure handling, progress, cancellation, cleanup and on-device performance. The current UI asks listeners to keep Pixie open during conversion and allows tab switching. The focused Flutter rerun could not access the SDK cache lockfile, and ADB could not start its daemon. This review changed the tracker only.

### 2026-12-24 — Git pre-push audit

Confirmed that `prototype/` is the Git root and that no tracked files match the current ignore rules. Git already ignores the existing APK outputs, Flutter caches, IDE files, Android SDK paths and standard Android signing files. `git check-ignore` found gaps for copied APKs and app bundles, `.env` files, `android/.kotlin/` and `android/app/build/`. Checked local Git history and current source for common credential patterns and found no matches. The history review used filename and token patterns. The audit changed this log only and required no app build or device test.

### 2026-12-24 — Downloads and on-device conversion

Final universal APK (56,652,155 bytes) passed analysis, 44 Flutter tests including the 5,000-song regression, and all five playback resource checks. Added encoding progress from decoded sample counts and cleared stale status when editing. Repeated the live Sintel conversion on the Android 17 emulator. MediaStore preserved the original and saved another 837,171-byte file with a (1) suffix, which Pixie displayed. The longer Big Buck Bunny video (YE7VzlLtp-4) stopped during the transfer. The interface reported the failure and Music/Pixie contained only the two complete MP3s. The intermediate percentage display, cancellation and physical A70 performance still need verification.

Replaced the generic manifest's video-first check with [direct audio selection](lib/youtube_audio.dart) and bounded transfers. Updated the [Downloads UI](lib/pages/downloads.dart) with paste and clear controls, a title, progress and the Music/Pixie destination. Moving the worker launch outside the UI listener fixed a startup failure reproduced on the emulator. The release converted Blender's 53-second Sintel trailer (HOfdboHvshg) to an 837,171-byte MP3. All Songs showed 4 of 4 tracks and a 0:52 duration. With airplane mode on and Wi-Fi off, the Android session resumed at 49,247 ms and advanced to the next track. The headless emulator provided no audible output. Two longer Big Buck Bunny transfers received HTTP 403 partway through desktop checks. Physical A70 conversion performance remains open.

### 2026-12-23 — Gradle native access warning

The reported warning identifies Gradle 9.3.1's native-platform loader. Left Java and build settings unchanged. The existing release APK passed tool/check_playback_resources.ps1 for all five icons. The exact launcher JDK and outcome of the reported invocation remain unconfirmed. No rebuild or device test. Phase 7 and next checks remain unchanged.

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
