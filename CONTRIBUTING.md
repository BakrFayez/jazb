# Contributing to Jazb

Thanks for your interest in improving Jazb. Issues and pull requests are welcome.

## Development setup

Requirements: Node.js 22.12+ and npm. The source lives at the repository root.

```sh
npm ci
npm run build   # type-checks the Electron main process and builds the renderer
npm start       # launches Electron (use a real display or Xvfb on Linux)
```

Notes:

- `npm run dev` starts Vite only; it has no Electron IPC, so app features that call the main process will not work in that mode.
- The end-to-end test is `npm run test:e2e` (`scripts/e2e.cjs`). It drives the real Electron app and downloads real files; see `README-AR.md` and `evidence/REPORT-AR.md` for its environment requirements (Xvfb at 1440×900, FFmpeg, internet).

## Building for Windows

On a prepared Windows machine:

```sh
npm run dist:win
```

Artifacts land in `release/`. `npm run dist:linux-win` is an alternative NSIS path from Linux; it patches the PE and does not sign the executable.

## Releases (maintainer)

Releases are prepared with `npm run release` (`scripts/release.mjs`) and published to GitHub Releases with the installer, its `.blockmap`, and `latest.yml` — the built-in updater depends on those files. The full release and update procedure, in Arabic, is in `UPDATE-AR.md`.

## Pull requests

- Keep changes focused, and describe what changed and how you tested it.
- Run `npm run build` before submitting; mention the result honestly — do not claim a test you did not run.
- Do not commit `node_modules/`, build output, cookies, or files containing private links.

## Reporting bugs

Use the bug-report issue template and include your Windows version, the Jazb version, reproduction steps and the exact error message — with private links and data redacted.

---

<div dir="rtl">

## المساهمة

المتطلبات: Node.js 22.12 أو أحدث وnpm، والمصدر في جذر المستودع. الأوامر الأساسية: `npm ci` ثم `npm run build` ثم `npm start`. تفاصيل بيئة اختبار E2E والبناء لويندوز وخطوات الإصدار مذكورة في القسم الإنجليزي أعلاه وفي `UPDATE-AR.md`. شكرًا لمساهمتك.

</div>
