# Changelog

All notable changes to Jazb are documented here, following [Keep a Changelog](https://keepachangelog.com/) and [Semantic Versioning](https://semver.org/).

## [Unreleased]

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
