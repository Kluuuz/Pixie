# 🎵 Pixie: 8-Bit Music Player

Pixie is an **Android-only, offline-oriented music player** built with **Flutter and Dart**. It combines a local music library with an 8-bit retro interface inspired by classic games and retro electronics.

The app scans Android storage for local audio, keeps playback and library data on the device, and provides a full set of playback and collection features without requiring an account.

## ✨ Features

### Library and playback

* Scan Android `MediaStore` for local music
* Play, pause, seek and skip tracks
* Resume paused sessions at the previous position
* Previous/next navigation, automatic track advance, shuffle and repeat
* Manual **Up next** queue
* Sleep timer
* Background playback with notification, lock-screen and Bluetooth controls
* Album, artist, folder, playlist and search browsing
* Saved sorting and library filters
* Favorites, recently played and most-played collections
* Custom playlist covers and track ordering
* Track information and deletion
* Automatic library refreshes when device audio changes

### Experimental downloads

Pixie can also attempt to download public YouTube audio and convert it to MP3 on the device. The audio source is resolved and downloaded on-device, decoded with Android `MediaCodec`, and encoded with LAME.

Paste a video link in Downloads and tap **Convert to MP3**. Keep Pixie open while it works. You can switch tabs and play local tracks. The job shows download and encoding progress. You can cancel until saving begins. Completed MP3s go to `Music/Pixie` and appear in All Songs when they match your filters.

Pixie starts yt-dlp on a background worker only after submission. It requests one audio stream, prefers M4A, checks storage and clears temporary files after conversion or cancellation. Progress polling pauses during active scrolling.

Android builds use youtubedl-android 0.18.1 for Python and QuickJS. Gradle downloads the pinned yt-dlp 2026.12.12 release from GitHub and checks SHA-256 before bundling it. A clean build requires network access. Playback and startup remain offline.

> YouTube download availability can vary and is not guaranteed. Longer downloads or some unavailable videos may fail with HTTP or transfer errors.

### Interface

* Pixel-inspired purple theme and custom retro artwork
* Home, All Songs, Downloads, search and now-playing screens
* Mini-player and expanded now-playing controls
* Lazy-loaded thumbnails and custom pixel icons

## 🎨 Aesthetic

The goal is to make a local music player feel like a small retro music device. The interface uses a pixel font, beveled frames, custom artwork and a limited lavender, plum and rose palette.

## 🛠️ Built With

* **Flutter**
* **Dart**
* **just_audio**
* **audio_service**
* **Android MediaStore**
* **Android MediaCodec**
* **LAME**

## 📂 How It Works

```text
Local Android Storage
          │
          ▼
MediaStore Library Scan
          │
          ▼
Filtered and Sorted Music Library
          │
          ▼
Playlists / Search / Collections
          │
          ▼
just_audio Playback + Android Media Session
```

For the optional download feature:

```text
YouTube Link
     │
     ▼
Resolve Public Audio Stream
     │
     ▼
Download to a Temporary Folder
     │
     ▼
Android MediaCodec PCM Decode
     │
     ▼
LAME MP3 Encoding
     │
     ▼
Save to Music/Pixie
```

Music library metadata, playlists, listening history and playback state are stored locally. Pixie does not require accounts or a separate streaming server.

## 📁 Main Project Areas

* `lib/main.dart` - app startup and playback initialization
* `lib/player.dart` - playback state, queue, filters and listening tracking
* `lib/collection.dart` - playlists and listening history
* `lib/pages/` - Flutter screens and retro UI components
* `android/app/src/main/kotlin/com/example/prototype/` - MediaStore, storage, artwork and MP3 conversion bridge
* `test/` - Flutter widget and regression tests

## 🧪 Verification

The project includes Flutter tests and Android release verification. Recorded checks cover large libraries, queue continuity, release resources and sample conversion behavior.

Remaining device checks include:

* Storage permissions and removable storage
* Large text and compact-screen layouts
* Bluetooth and lock-screen interruptions
* Battery and sustained-playback behavior
* Reliable conversion of longer videos

Release builds and manual device observations are tracked in [`PROGRESS.md`](PROGRESS.md).

## 📱 APK

Debug, profile and release APK builds can be created for Android devices with Flutter.
