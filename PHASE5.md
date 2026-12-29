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

## Itel A70 during conversion · 2026-12-27

Itel A70, Android 13, 720 × 1612 at 60 Hz. All Songs initially showed 40 of 49 tracks and the test added three MP3s. The test used instrumented ARM64 release builds, a synthetic local track playing in Pixie, four alternating 750 ms drags per sample and Flutter raster timings in the phone log. A USB loopback server served the same 12-minute AAC file on both builds. It cut the first response at 1 MiB so the downloader had to resume. The measurements exclude YouTube resolution.

| While playing | Raster median | Raster p95 | Raster frames over 16.67 ms | PSS snapshot |
| --- | ---: | ---: | ---: | ---: |
| Before · playback alone | 10.89 ms | 17.23 ms | 25 / 200 | 116,910 KiB |
| Before · download | 10.30 ms | 16.47 ms | 10 / 242 | 133,299 KiB |
| Before · encoding | 16.24 ms | 18.26 ms | 63 / 192 | 123,278 KiB |
| Before · encoding repeat | 12.17 ms | 20.65 ms | 27 / 204 | 124,604 KiB |
| After · playback alone | 12.17 ms | 18.39 ms | 23 / 207 | 113,903 KiB |
| After · download | 11.08 ms | 17.08 ms | 17 / 203 | 131,429 KiB |
| After · encoding | 10.74 ms | 11.61 ms | 0 / 207 | 121,429 KiB |
| After · encoding repeat | 10.96 ms | 16.94 ms | 13 / 206 | 121,048 KiB |
| After · encoding repeat 2 | 10.81 ms | 13.10 ms | 0 / 207 | 121,843 KiB |

The first AAC run encoded in about 163 seconds and published a 12:00 file. The second build throttled progress updates and yielded between encoding chunks during active scrolling. Its three encoding samples had 13 of 620 frames over budget, compared with 90 of 396 before. The download samples varied in the opposite direction. The second job was cancelled during encoding to check cleanup. Android reported active playback throughout the gestures. These are short raster samples with a small library. They do not measure audible gaps, sustained battery use, or the time to complete a full conversion under continuous scrolling.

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


## Compact library and typography · 2026-12-28

The Android 13 A70 ran two isolated ARM64 release builds with 5,000 generated tracks and identical long titles and fallback art. A temporary package opened All Songs directly, supplied a mock MediaStore response, and ran four linear 1,800 logical pixel scrolls in alternating directions at 750 ms each per sample. Flutter reported build and raster times. The installed player and personal library were separate. Removed the temporary package after testing.

| Build | Sample | Frames | UI median / p95 (ms) | Raster median / p95 (ms) | Raster over 16.67 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| Previous | First | 196 | 4.70 / 9.05 | 14.19 / 19.33 | 39 |
| Updated | First | 186 | 5.19 / 15.20 | 16.23 / 17.89 | 60 |
| Previous | Repeat 1 | 196 | 4.54 / 7.72 | 16.09 / 18.97 | 74 |
| Updated | Repeat 1 | 196 | 4.59 / 8.33 | 15.58 / 18.36 | 51 |
| Previous | Repeat 2 | 190 | 5.15 / 9.21 | 10.79 / 18.11 | 21 |
| Updated | Repeat 2 | 194 | 4.78 / 7.59 | 15.92 / 18.60 | 48 |

After scrolling, one dumpsys meminfo sample showed 125,042 KiB PSS before and 117,820 KiB after. The first harness tried to access a missing scroll state in an extra invocation. Both reported runs used a guard and finished all three samples without a logged exception. The harness used the scrolling changes under test before the final compact app title and unusually long metadata adjustments.

The two repeat samples combined had 95/386 raster frames over budget before and 99/390 after. Variation between runs was large. The first pass took more UI time with long names. No sustained speedup or memory reduction is established. Test real album covers, playback, prolonged scrolling and power consumption separately.


## Title layout and background playback · 2026-12-29

Compared the last UI commit and the updated title measurement in two instrumented ARM64 releases. The Itel A70 (Android 13, 720 × 1612 at 60 Hz) used an isolated app ID. Removed the benchmark manifest’s explicit internet permission. Local audio came from MediaStore. Each sample ran four alternating linear scrolls of 1,800 logical pixels over 750 ms each followed by a 1.2 s drain. Titles kept their endpoints. Flutter frame timings and the method channel counters below are specific to this test. The package was removed after testing.

| Collection | Layout | First frames | First UI p95 | First raster p95 | Repeat UI p95 | Repeat raster p95 | Title measurements |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 5,000 generated long names | Binary search | 194 | 12.32 ms | 18.12 ms | 8.50 / 9.14 ms | 16.94 / 18.19 ms | 334 |
| 5,000 generated long names | Width estimate | 192 | 9.73 ms | 17.99 ms | 8.35 / 7.66 ms | 18.92 / 17.90 ms | 130 |
| 43 filtered local files, muted playback | Binary search | 186 | 15.13 ms | 17.19 ms | 8.47 / 9.05 ms | 18.18 / 18.07 ms | 255 |
| 43 filtered local files, muted playback | Width estimate | 197 | 10.93 ms | 18.65 ms | 9.30 / 7.73 ms | 18.41 / 18.66 ms | 119 |

The generated library made 36 thumbnail requests on both builds. Device tracks made 30 on each, all misses. The updated app made 61% fewer title measurements for simulated names and 53% fewer for local tracks. First-pass UI p95 dropped by 2.59 ms and 4.20 ms respectively. Raster p95 still exceeded 16.67 ms in several runs. Repeat samples and artwork costs vary, so treat these short runs as evidence of lower title measurement work. No general frame-rate or memory improvement is established. Before and after local positions moved from 1.75 to 14.53 seconds and 1.73 to 14.50 seconds while scrolling. Both resumed after pausing. Synthetic scrolling used paused playback. A memory snapshot after the generated runs was 107,426 versus 94,460 KiB PSS.

A further temporary run with the 43-track phone library muted Pixie's internal player and sent it to the background after automated scrolling. Frame samples during playback showed first UI/raster p95 of 17.26/18.54 ms and repeats of 8.77/18.46 and 8.65/16.42 ms. The player reported playing with no failure at 30, 90, 210, 270 and 300 seconds. The last position was 317,385 ms including the setup and scroll time. Memory samples started at 118,267 KiB PSS, reached 126,693 KiB at an early sample and ended at 80,729 KiB after stop. Swap increased so the lower final PSS does not imply a lower footprint. USB power was present throughout and battery level stayed at 50%. The run does not establish discharge rate, audible continuity or prolonged temperature behavior. It used an instrumented release variant, independent of the distribution signing and Downloads startup changes.
