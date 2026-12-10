# Changelog

All notable changes to Jazb are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-10

### Added

- First public release of Jazb — an open-source Windows 10/11 (x64) desktop downloader for video, audio and playlists, with an Arabic RTL interface and an English LTR interface, powered by yt-dlp and FFmpeg.
- Video in MP4, MKV and WEBM; audio in MP3, M4A, WAV and FLAC (availability depends on the source).
- Playlists of up to 100 items with range selection, invert, reorder and file-name preview.
- 1–5 concurrent downloads, pause/resume, and a searchable history with JSON/CSV export.
- TXT import of up to 100 unique links, and local video conversion with FFmpeg.
- Dark and light themes, system-tray and notifications, locally bundled Cairo and Inter fonts (no font CDN).
- Download-engine updates from Settings; the queue is saved locally and restored paused after restart.
- Built-in application updates via electron-updater from this repository's GitHub Releases: a check on launch and every 6 hours, nothing downloads or installs without the user's approval, and no automatic install on quit. See `UPDATE-AR.md`.

### Notes

- The v1.0.0 release ships both the Windows installer (`Jazb-1.0.0-x64.exe`) and the portable ZIP (`Jazb-1.0.0-x64-portable.zip`).
- Automatic updates apply to the NSIS installer edition only; the portable ZIP is not an update channel and is updated manually.
- The installer is not commercially code-signed, so Windows SmartScreen may warn. Verify the SHA-256 checksum against the `SHA256SUMS` file attached to the release. Update packages are verified by SHA-512 against `latest.yml` before install; that detects corruption, it is not publisher signing.
- Verification for this release: the source build was verified with `npm ci` and `npm run build`; the published installer was hash-verified (SHA-512) against `latest.yml`, and the portable ZIP passed an integrity check. See `evidence/` for the developer's test reports. No Windows installation test was run by the repository maintainer in this round.

---

<div dir="rtl">

## [1.0.0] - 2026-12-10

### الجديد

- أول إصدار عام من جذب — تطبيق سطح مكتب مفتوح المصدر لويندوز 10 و11 (x64) لتحميل الفيديو والصوت والقوائم، بواجهة عربية RTL وإنجليزية LTR، ويعتمد على yt-dlp وFFmpeg.
- تحديث مدمج للتطبيق نفسه عبر GitHub Releases باستخدام electron-updater (لنسخة المثبّت فقط، وبموافقة المستخدم قبل التنزيل والتثبيت) — راجع `UPDATE-AR.md`.
- بقية التفاصيل والملاحظات (المثبّت والحزمة المحمولة، غياب التوقيع التجاري، والتحقق من البناء والبصمات) مذكورة في القسم الإنجليزي أعلاه وفي تقارير `evidence/`.

</div>
