# Contributing

Issues and pull requests are welcome.

## Setup

Node.js 22.12+ and npm. The source is at the repository root.

```sh
npm ci
npm run build   # type-check + production build
npm start       # Electron (real display or Xvfb)
```

`npm run dev` runs Vite only, without Electron IPC. The end-to-end test is `npm run test:e2e`; its environment (Xvfb 1440×900, FFmpeg, internet) is described in `README-AR.md` and `evidence/REPORT-AR.md`.

## Windows build

```sh
npm run dist:win   # artifacts in release/
```

## Pull requests

- Keep changes focused; state what changed and what you actually tested.
- `npm run build` must pass. Do not claim a test you did not run.
- Do not commit `node_modules/`, build output, cookies, or private links.

## Releases (maintainer)

`npm run release` prepares a release; publish each platform’s artifacts with its `.blockmap` and channel file (`latest.yml`, `latest-linux.yml`, `latest-mac.yml`) to GitHub Releases — the built-in updater requires them. The desktop release stays Latest and carries all three channel files, because the desktop updater resolves its channel from the Latest release. Android ships as its own `android-v<version>` release, always created with `make_latest=false` so it never takes the Latest flag from the desktop release. Full procedure: `UPDATE-AR.md`.
