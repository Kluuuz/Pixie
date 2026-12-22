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

No phone was connected. Compare the same phone and library across builds, recording model, Android version, song count, startup, refresh, scrolling frame times, memory and battery over prolonged playback. Check actual sound, removable storage, headset disconnection, Bluetooth, interruptions, secured lock-screen controls and notification reopening in airplane mode. Repeat after signing the distribution build.
