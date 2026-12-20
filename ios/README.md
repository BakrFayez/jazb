# Jazb for iOS (1.0.2)

A native SwiftUI app — same identity, screens and flow as the other Jazb
versions (New Download, Queue, History, Built-in Browser, Settings, About),
with an engine designed for what iOS actually allows.

- Bundle ID `com.bakrdev.jazb` · version 1.0.2 (build 1) · iOS 16.0+ · Swift 5
- No third-party Swift dependencies. The one bundled C library is
  **libmp3lame** (LAME 3.100, LGPL — see "Real MP3" below), built by CI.
- Arabic by default with an English toggle in Settings and real RTL/LTR
  switching; Cairo typeface when the font files are bundled (CI downloads
  the OFL Cairo variable font, fail-soft — the app registers bundled fonts
  at launch and falls back to the system font when they are absent).

## Build route

The IPA is built by GitHub Actions on a macOS runner and published,
**unsigned**, on the `ios-v1.0.2` release. The workflow (`ios-ipa.yml`, to be
placed at `.github/workflows/ios-ipa.yml`) is manual-dispatch and:

1. Builds **libmp3lame 3.100** from the pinned source tarball
   (SourceForge, with the Debian pool mirror as fallback) with clang
   against the iPhoneOS SDK for arm64, and stages it into
   `ios/Vendor/lame/{include,lib}`. This step **fails the build loudly**
   if the library cannot be produced — an app without real MP3 must never
   ship silently.
2. Downloads the Cairo font (fail-soft) into `ios/Jazb/Fonts/` — a build
   phase copies any fonts found there into the app bundle.
3. Copies the app icon from the repository's `assets/icon-1024.png` into
   the AppIcon appiconset.
4. Runs `xcodebuild` for a generic iOS device with
   `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`.
5. Packages `Payload/` into `Jazb-iOS-1.0.2-unsigned.ipa`, uploads it as a
   workflow artifact, and publishes it on the `ios-v1.0.2` release with
   `--latest=false` — the desktop release keeps the Latest flag, exactly
   like the `android-v*` rule.

Local builds in Xcode work the same way, except step 1 must be done by
hand first (or on a machine where `ios/Vendor/lame` is already populated):
without `libmp3lame.a` and `lame.h` the link fails by design.

## Signing & installing (Bakr)

The IPA is unsigned. Sign it with your own Apple Developer certificate
and install it yourself, e.g.:

- **iOS App Signer** (macOS) with your `.p12` + provisioning profile,
  then install the signed IPA via Xcode's Devices window or Apple
  Configurator; or
- an on-device signer such as **Feather/ESign** using your certificate; or
- **Sideloadly/AltStore** with your Apple ID if you prefer the free
  provisioning route (7-day expiry applies there).

## The engine — honest scope

iOS cannot run yt-dlp/FFmpeg as external processes, so the engine is
web/browser-based, plus one native module. It is **not** yt-dlp and does
not claim to be.

### Paste-a-link resolver
A hidden `WKWebView` loads the page; injected JavaScript extracts the
candidates the page exposes — `og:video` / `og:video:secure_url`,
`og:audio`, `twitter:player:stream`, `<video>`/`<audio>`/`<source>`
elements, and JSON-LD `contentUrl`. Direct media links resolve instantly
without a webview. Candidates are ranked like the other versions
(manifests and longer/larger items first; very short items are labelled
"possible ad").

### Built-in browser
A `WKWebView` browser that collects media as you browse: performance-log
resource URLs, media elements (via an injected scanner), and navigations
that turn out to be downloads. Popup windows are refused. The page's
cookies and referer are handed to the download engine where possible.

### Native YouTube engine (best-effort)
For YouTube links (watch, youtu.be, Shorts, Music), a native module asks
the **Innertube player API** with the standard built-in IOS and ANDROID
client identities, and reads `streamingData`:

- Progressive MP4 formats are offered directly.
- If the best adaptive MP4 (AVC) video beats them, the video + best AAC
  audio pair is downloaded as one item and **remuxed into a single
  standard MP4** with an `AVAssetReader` + `AVAssetWriter` passthrough
  pipeline (samples copied untouched, timestamps preserved). The
  previous `AVMutableComposition`/`AVAssetExportSession` merge failed
  on-device against these fragmented-MP4 (DASH) files; if the remux
  fails, the download **fails** — a soundless video-only file is never
  recorded as a completed download.
- Formats protected by `signatureCipher` are deciphered best-effort by
  extracting the cipher function from the player's `base.js` and running
  it in JavaScriptCore. The `n` parameter is **not** transformed, so
  YouTube may throttle some downloads (they still download).
- Token-gated responses, non-OK playability (login-required, region,
  age), DRM and live streams make the engine **decline** — the app then
  falls back to the webview resolver, and finally suggests the built-in
  browser. Nothing is ever faked.

YouTube changes its server behavior without notice; this engine is
best-effort by design and the browser fallback always remains.

**Client identities rot.** The Innertube client versions hardcoded in
`YouTubeEngine.swift` are retired by YouTube without notice; once a pair
is retired the player API answers HTTP 400, the engine declines, and the
app quietly falls back to the browser — which looks like "the engine
finds nothing", not like an error. The original 19.09.x pair died
exactly this way and was replaced for 1.0.1 with IOS 20.10.4 /
ANDROID 20.10.38 (verified live against real videos on 2026-12-20:
status OK, direct URLs, no cipher). Re-verify the pair periodically and
bump the versions when they start failing.

### Downloads
- Direct files: background `URLSession` → `Documents/Downloads`
  (visible in the Files app), with progress, pause/resume where
  URLSession allows, and completion notifications (Settings toggle,
  default ON).
- Engine streams (YouTube/googlevideo): a **chunked ranged downloader**
  on a foreground `URLSession` — sequential bounded **2 MiB Range
  requests** carrying the User-Agent of the client that minted the URL
  (googlevideo refuses plain GETs and open-ended ranges; bounded ranges
  are answered like the official player fetches them). The total size
  is learned from the first chunk's `Content-Range`. If a URL is
  refused (403) mid-download, the same video is **re-resolved once**
  through the engine and the download resumes at the current offset
  with the fresh URL; a second refusal fails the item in the Queue.
  Adaptive pairs are fetched as two legs of one queue item and remuxed
  (see above); a pair only ever completes as a real merged MP4.
- HLS (`.m3u8`): `AVAssetDownloadTask` into the system media store, then
  an `AVAssetExportSession` export to MP4 in Downloads. If the export
  fails, the asset is kept for in-app playback and the history entry
  says exactly that.

### Real MP3
"MP3 — الصوت فقط / MP3 — audio only" produces a **real .mp3**: the
downloaded file's audio track is decoded to 16-bit PCM with
`AVAssetReader` and encoded with the bundled **libmp3lame** at
**192 kbps CBR**, with an ID3v2 title tag. An M4A export remains only as
an internal fallback for files whose audio cannot be decoded/encoded,
and the history entry is labelled when that happens.

**Known limitation:** AVFoundation cannot decode Opus/WebM audio, so MP3
extraction works for MP4/AAC and other AVFoundation-decodable sources.
WebM/Opus items still download as video, but their audio cannot be
MP3-extracted on iOS; the history entry then keeps the original file and
says so.

### History
Completed items show the content's real title (never the bare host,
which appears as a subtitle) and real artwork — the YouTube thumbnail
or the page's og:image, disk-cached — falling back to a frame generated
from the video file itself, and only then to the gold-on-black mark.
Items are stored in Documents, deletable together with their files, and
persisted as JSON in Application Support.

Downloads are integrity-checked: if a server answers a stream request
with an HTML page, the download **fails** — the item stays in the Queue
in a failed state with the reason, the payload is deleted, and no
history entry is written. A 1.0 bug recorded such pages (~155 KB of
HTML) as completed downloads; 1.0.1 makes that impossible. Likewise,
a 1.0.1 device test showed adaptive pairs "completing" as soundless
video-only files when the old composition-based merge failed; 1.0.2
removes that path entirely — a pair whose remux fails is a failed
download, never a history entry.

## Licensing note

LAME 3.100 is LGPL-licensed (https://lame.sourceforge.io). It is linked
as a static library built from the unmodified upstream source in CI.
If the LAME cross-build ever proves unreliable in CI, the designated
fallback encoder is **Shine** (fixed-point, simpler build, somewhat
lower quality) — the workflow currently builds LAME and fails loudly
rather than shipping without MP3.
