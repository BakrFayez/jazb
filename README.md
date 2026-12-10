<p align="center">
  <img src="assets/icon-512.png" width="160" alt="جَذب · Jazb">
</p>

# جَذب · Jazb

One link. We take care of the rest.

[العربية](README-AR.md) · [Website](https://jazb-desktop-3p7tz4rsg08007cfny9hkg0g000000000000008.salix-sites.comma.surf/)

![Windows 10/11](assets/badge-windows.svg) ![Electron](assets/badge-electron.svg) ![MIT](assets/badge-license.svg) ![Version 1.0.0](assets/badge-version.svg)

![Jazb](assets/readme-header.png)

## What is Jazb?
An open-source Windows 10/11 x64 desktop downloader for video, audio and playlists, with Arabic RTL and English LTR interfaces. **One link. We take care of the rest.**

## Screenshots
![Home](assets/screenshot-01-home.png)

![Download progress](assets/screenshot-02-downloading.png)

![Playlist selection](assets/screenshot-03-playlist.png)

More: [History](assets/screenshot-04-history.png) · [Settings](assets/screenshot-05-settings.png) · [Light theme](assets/screenshot-06-light.png) · [English interface](assets/screenshot-07-english.png).

## Features
Video/audio formats, playlist selection, 1–5 concurrent downloads, resumable queue, searchable history, local conversion, dark/light themes and optional clipboard monitoring. Availability depends on the source.

## How it works
Paste a link, select quality/format and destination, then download. The first launch needs internet to install yt-dlp, FFmpeg and FFprobe.

## Download
Get `Jazb-1.0.0-x64.exe` to install, or extract `Jazb-1.0.0-x64-portable.zip` and run `Jazb.exe`. Download from [Releases](https://github.com/BakrFayez/jazb/releases/latest). Verify SHA-256 checksums against the SHA256SUMS file attached to the release. In-app automatic updates apply to the installer edition only; the portable ZIP is updated manually.

## Build from source
Requires Node.js 22.12+ and npm. From the repository root, run `npm ci`, `npm run build`, then `npm start`. On Windows, `npm run dist:win` creates artifacts in `release/`. Commands match package.json. The source build was verified (`npm ci` + `npm run build`) while preparing this repository; the published Windows installer is the developer's build, hash-verified (SHA-512) against latest.yml. No Windows installation test was run in this round.

## Settings
Use Ctrl+, for destination, quality, concurrency, theme, language and network preferences. Clipboard monitoring is optional and off by default.

## Privacy
Settings and history stay local. Media sources and tool repositories receive necessary network requests. Cookies remain local; redact private links and logs before sharing.

## Limitations
No DRM bypass or protected-content access. Download only authorized content. The unsigned release may trigger SmartScreen. Resume depends on the server. The app updates itself from GitHub Releases via electron-updater (checks on launch and every 6 hours; nothing downloads or installs without your approval; installer edition only — see [the update guide](UPDATE-AR.md)). Engine updates are separate.

## Troubleshooting
Check connectivity, permissions, disk space and engine setup. Resume restored paused jobs manually. Report reproducible issues without private data via [Issues](https://github.com/BakrFayez/jazb/issues).

## Thanks
Electron, React, TypeScript, Vite, yt-dlp, FFmpeg, Cairo, Inter and Primer Octicons. Third-party licenses apply independently; Jazb uses [MIT](LICENSE).

