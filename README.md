<p align="center">
  <img src="assets/icon-512.png" width="160" alt="جَذب · Jazb">
</p>

# جَذب · Jazb

One link. We take care of the rest.

[العربية](README-AR.md) · [Website](https://bakrfayez.github.io/jazb/)

![Windows 10/11](assets/badge-windows.svg) ![Linux](assets/badge-linux.svg) ![macOS](assets/badge-macos.svg) ![Android](assets/badge-android.svg) ![MIT](assets/badge-license.svg) ![Version 1.0.3](assets/badge-version.svg)

![Jazb](assets/readme-header.png)

## What is Jazb?
An open-source video, audio and playlist downloader for Windows, Android, Linux and macOS, with Arabic RTL and English LTR interfaces. **One link. We take care of the rest.**

## Screenshots
![Home](assets/screenshot-01-home.png)

![Download progress](assets/screenshot-02-downloading.png)

![Playlist selection](assets/screenshot-03-playlist.png)

More: [History](assets/screenshot-04-history.png) · [Settings](assets/screenshot-05-settings.png) · [Light theme](assets/screenshot-06-light.png) · [English interface](assets/screenshot-07-english.png) · [About](assets/screenshot-08-about.png) · [Download complete](assets/screenshot-09-success.png).

## Features
Video/audio formats, playlist selection, 1–5 concurrent downloads, resumable queue, searchable history, local conversion, dark/light themes and optional clipboard monitoring. Availability depends on the source.

A built-in browser captures streams precisely when a direct download fails — parsed and ranked HLS/DASH/direct candidates, ads and popups blocked — and every download first offers a choice of Video or MP3 (audio only). Playlists download into a folder named after the playlist, history shows each item's real thumbnail, and notifications run through a single on/off toggle in Settings.

## How it works
Paste a link, select quality/format and destination, then download. The first launch needs internet to install yt-dlp, FFmpeg and FFprobe.

## Download

Desktop 1.0.3 covers Windows, Linux and macOS; Jazb for Android is at 1.2. All builds are published on [GitHub Releases](https://github.com/BakrFayez/jazb/releases). Verify downloads against the SHA256SUMS file attached to each release.

### Windows 10/11 (x64)
- [Installer](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-x64.exe) — standard install, with in-app automatic updates.
- [Portable ZIP](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-x64-portable.zip) — extract and run `Jazb.exe`; updated manually.

### Android
- [APK](https://github.com/BakrFayez/jazb/releases/download/android-v1.2/Jazb-Android-v1.2.apk) — requires Android 8.0 or later. App updates are delivered through this release channel and are required when published.

### Linux
- [AppImage](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-x86_64.AppImage) — runs without installation.
- [.deb](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-amd64.deb) — Debian/Ubuntu package.
- [tar.gz](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-x64.tar.gz) — plain archive.

### macOS
- [Apple Silicon](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-arm64.zip) · [Intel](https://github.com/BakrFayez/jazb/releases/download/v1.0.3/Jazb-1.0.3-x64.zip) — unsigned builds; on first launch, right-click the app and choose Open.

## Build from source
Requires Node.js 22.12+ and npm. From the repository root, run `npm ci`, `npm run build`, then `npm start`. On Windows, `npm run dist:win` creates artifacts in `release/`. Commands match package.json. The source build was verified (`npm ci` + `npm run build`) while preparing this repository; the published Windows installer is the developer's build, hash-verified (SHA-512) against latest.yml. Installation and the in-app update from an older installed version were verified on a real Windows machine on 2026-12-11, and the app runs well.

## Settings
Use Ctrl+, for destination, quality, concurrency, theme, language and network preferences. Clipboard monitoring is optional and off by default.

## Privacy
Settings and history stay local. Media sources and tool repositories receive necessary network requests. Cookies remain local; redact private links and logs before sharing.

## Limitations
No DRM bypass or protected-content access. Download only authorized content. The unsigned release may trigger SmartScreen. Resume depends on the server. The app updates itself from GitHub Releases via electron-updater (checks on launch and every 6 hours; nothing downloads or installs without your approval). In-app installation covers the Windows installer and the Linux AppImage; the portable ZIP, .deb, tar.gz and the unsigned macOS builds are updated by downloading the new release — see [the update guide](UPDATE-AR.md). Engine updates are separate.

## Troubleshooting
Check connectivity, permissions, disk space and engine setup. Resume restored paused jobs manually. Report reproducible issues without private data via [Issues](https://github.com/BakrFayez/jazb/issues).

## Thanks
Electron, React, TypeScript, Vite, yt-dlp, FFmpeg, Cairo, Inter and Primer Octicons. Third-party licenses apply independently; Jazb uses [MIT](LICENSE).
