# Changelog

All notable changes to Jazb are documented here, following [Keep a Changelog](https://keepachangelog.com/) and [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.4] - 2026-12-12

Maintenance release — update reliability and display fixes.

- Hardened in-app updates after a field failure in which an older install found the new version but every download failed instantly: update downloads are now plain full downloads with no differential reconstruction, the updater prepares and write-tests its cache folder before downloading, update errors are logged in full, a failed download is retried once after a cache reset, and the update card names the actual failure (check, download, cache or damaged install) and offers a manual installer download when a download cannot complete.
- Fixed built-in browser stream candidates showing a false "0 KB" size: a stream candidate now shows a size only when it is known or estimated from the manifest bandwidth and duration; otherwise it shows the duration alone.
- Fixed cached history thumbnails being saved under a misleading file extension: a cached thumbnail now carries the extension of its real image format.
- Fixed the Settings filename-template field rendering garbled in the Arabic (RTL) interface; the field now always renders left-to-right. The stored value was already correct.
- Cleaned the default filename template of a stale fragment: new downloads are named `%(title)s [%(id)s].%(ext)s`. Existing users' saved templates are unchanged.
- Corrected the macOS build script to produce the per-architecture zip packages (x64 and arm64) that are actually shipped, instead of a universal build.

## [1.0.3] - 2026-12-12

- Added a built-in browser with precise stream detection: HLS/DASH manifests and direct media files are parsed and ranked into a short candidate list (main content badged, short items labeled as possible ads, DRM-protected streams labeled and never downloadable), popups and well-known ad/tracker domains are blocked, and downloads run through the normal queue with the page's referer, cookies and user agent. A failed download now offers to open its link in the built-in browser.
- Added an MP3 choice at download time: starting any download — single, playlist, bulk or from the built-in browser — first asks Video or "MP3 — audio only". The manual converter is unchanged.
- Playlists now download into a subfolder named after the playlist inside the downloads folder; an existing folder is reused.
- Downloaded items show their real thumbnail in history and the queue: the source poster when available, otherwise a frame generated from the finished file. Thumbnails are cached locally and removed with their history entry.
- The Windows installer no longer creates a desktop shortcut when updating an existing installation (a fresh install still creates it once), and the Start Menu entry stays single; Linux packages keep a single .desktop entry that is overwritten in place, and macOS has no installer.
- Removed the "Electron" label next to the app name everywhere a user can see it: the About version pill shows the version only, notifications, tray, dialogs and the Linux/macOS app names read "Jazb" only, and the built-in browser sends a standard browser user agent with no Electron token.
- Notifications: every OS notification now goes through the single Settings toggle ("Notifications", on by default), and completion notifications name the finished file.
- Fixed the About screen showing the GitHub icon twice; it now appears once.
- Polish: progress bars and speed readouts are smoothed, views and job cards transition subtly, and the built-in browser uses the same names and labels as the Android app.
- electron-updater 6.8.11 → 6.8.12; electron-builder 26.18.0 → 26.18.1. Electron 39.8.10 and Vite 7.3.8 were already current.


## [1.0.2] - 2026-12-11

- Fixed engine provisioning on macOS: the macOS yt-dlp build is now downloaded on macOS instead of the Linux build, and FFmpeg/FFprobe are also located in `/usr/local/bin` and `/opt/homebrew/bin` (Homebrew paths).
- Fixed first-run engine preparation on macOS and Linux: when FFmpeg/FFprobe are not installed on the system, static builds are downloaded automatically instead of engine preparation failing; the downloaded yt-dlp is made executable immediately after download, so a later failure can no longer leave it unusable.
- Fixed in-app updates to use the updater for each platform (NSIS on Windows, AppImage on Linux, the macOS updater on macOS) instead of the Windows updater on all platforms.

## [1.0.1] - 2026-12-10

Maintenance release — dependency and security updates only; no feature changes.

- Electron 39.2.7 → 39.8.10 (latest patch of the 39 line).
- electron-builder 26.0.12 → 26.18.0; Vite 7.2.2 → 7.3.8; Playwright 1.57.0 → 1.65.2 (build/test tooling).
- Runtime dependencies unchanged; production audit remains clean.

## [1.0.0] - 2026-12-10

First public release.

- Windows 10/11 (x64) desktop downloader for video, audio and playlists — Arabic RTL and English LTR interfaces, powered by yt-dlp and FFmpeg.
- Formats: MP4, MKV, WEBM video; MP3, M4A, WAV, FLAC audio (availability depends on the source).
- Playlists up to 100 items, 1–5 concurrent downloads, pause/resume, searchable history with JSON/CSV export, TXT link import, local conversion.
- Dark/light themes, tray and notifications, bundled Cairo and Inter fonts.
- Built-in app updates via electron-updater from GitHub Releases (installer edition only; approval before download and install). See `UPDATE-AR.md`.
- Release assets: installer `Jazb-1.0.0-x64.exe` and portable `Jazb-1.0.0-x64-portable.zip`, with `SHA256SUMS`. The build is unsigned; SmartScreen may warn.
