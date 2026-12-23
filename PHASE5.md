# Pixie Android release verification

Tested the universal release APK on the Android 17 (API 37) x86_64 emulator with three local songs. Both builds used the same emulator and library. The project uses a debug signing key for release testing. Use a private release key before distribution.

| Measurement | Original release | Updated release |
| --- | --- | --- |
| Start a local track | Android rejected the notification and Pixie crashed | Plays in airplane mode with Wi-Fi off |
| Android launch TotalTime, ms | 4774, 1848, 1787 | 3220, 2127, 1905 |
| Home PSS after third launch, KiB | 85,674 | 86,418 |
| Universal APK, bytes | 54,903,325 | 54,917,729 |
| Playback controller notifications across two unchanged scans, 5,000 simulated tracks | 2 | 0 |

Launch times use three process restarts with `am start -S -W` after each install. Android measures activity launch. Library readiness can take longer. The median increased by 279 ms. With three noisy measurements and one memory snapshot per build, there is no clear startup or memory improvement.

The original release crashed on playback, preventing a live comparison during playback. The updated release used 102,375 KiB PSS after two scans and swipe gestures and 103,408 KiB shortly after screen-off. The two scans took 110 ms and 94 ms from an emulator log marker just before input to the last of four Android scanner callbacks. Those intervals exclude the final query and render. The audio output frame counter advanced on the same stream throughout.

## Regression checks

Run from `prototype/` with Android build-tools on PATH or supply the full path to `aapt2.exe` via `-Aapt2`.

```powershell
flutter analyze
flutter test
flutter build apk --release
./tool/check_playback_resources.ps1
```

Analysis passed and all 36 Flutter tests passed. The large-library test checks duplicate removal, lazy rendering, scrolling, retained position and continuous playback through two refreshes. Separate tests cover changed metadata and track removal. The three real tracks fit on screen, so the emulator swipes cannot establish scrolling performance for a large library.

Android resolves the notification and transport icons by name at runtime. The APK check failed on the original release and passed after adding the resource keep rules. Repeat the check on each packaged release.

## Offline playback

The updated APK played a 170-second local song in airplane mode. Pixie stayed active after going Home and turning off the screen for over two minutes. It automatically advanced to the second track in the same process. Screen-off media commands paused, resumed, advanced and returned to the previous track. Notification pause and resume worked. Tapping the media card opened Now Playing on the correct track at about 20 seconds with one active stream.

The host output meter reported zero samples below 0.0001 across 2,155 samples over 110 seconds during scans, gestures and background playback. The emulator driver logged two tinyalsa timeouts. Sampling cannot exclude brief gaps or establish gapless track transitions.

## Remaining physical checks

The emulator runs above had no phone connected. Physical scrolling measurements are recorded below. The phone still needs startup, refresh, and prolonged playback comparisons. Check actual sound, removable storage, headset disconnection, Bluetooth, interruptions, secured lock-screen controls and notification reopening in airplane mode. Repeat after signing the distribution build.

## Itel A70 scrolling · 2026-12-23

Measured the Itel A70 (A665L) on Android 13 at 720 × 1612 and 60 Hz. All Songs showed 38 of 47 tracks with the user's filters. The installed APK matched the workspace release. Three automated 750 ms drags on that release showed presentation gaps of roughly 100–150 ms on the Flutter SurfaceView.

Compared ARM64 profile builds from the same app code using Impeller OpenGLES and Skia. For each trial, ADB swiped 610 physical pixels in each direction at 750 ms per drag or 160 ms per fling. The cold trial also opened All Songs. Flutter's UI `Frame` slices and raster `GPURasterizer::Draw` slices were measured separately. The 60 Hz frame budget was 16.67 ms.

| Trial | Impeller UI p95 | Impeller raster median / p95 | Skia raster median / p95 |
| --- | ---: | ---: | ---: |
| First drags, paused | 101.17 ms | 155.71 / 167.39 ms (17 frames) | 92.28 / 177.65 ms (32 frames) |
| Repeat drags, paused | 8.27 ms | 155.27 / 165.01 ms (15 frames) | Incomplete capture |
| Flings, paused | 31.10 ms | 153.09 / 155.00 ms (8 frames) | 85.71 / 114.31 ms (15 frames) |
| Repeat drags, playing | 11.74 ms | 158.27 / 163.30 ms (15 frames) | 85.56 / 101.74 ms (29 frames) |
| Flings, playing | 30.94 ms | 151.95 / 159.58 ms (8 frames) | 80.31 / 83.82 ms (17 frames) |

Every captured raster frame in these trials exceeded budget. During the Impeller repeat drags with playback paused, the median layer-tree paint took 0.14 ms and the median GLES command encoding took 115.90 ms. This puts the sustained delay in rendering on this phone. The first opening and fast flings also produced UI spikes. Thumbnail reads and the library's mix of embedded versus fallback art were not measured, so their contribution remains open. One post-test profile PSS snapshot per renderer was 148,026 KiB for Impeller and 122,675 KiB for Skia.

These were short automated gestures on one phone and one library. The alternate build was a profiling experiment, and the original release was reinstalled in place and verified by SHA-256. The temporary profile manifest change was reverted. Next, compare shared rasterized fallback art with the existing vector scenes on the A70, confirm the result with finger scrolling, and check another Android device before considering a renderer change for distribution.
