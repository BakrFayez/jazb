import Foundation
import WebKit
import UIKit

/// What a page resolution produced: the page's real title (og:title,
/// falling back to the document title), its artwork (og:image), and the
/// verified media candidates. All three may be empty/nil — an empty
/// candidate list is an honest result, never padded with fakes.
struct PageResult {
    var title: String = ""
    var thumbnailURL: URL? = nil
    var candidates: [StreamCandidate] = []
}

/// Paste-a-link resolution, the iOS way: there is no yt-dlp on iOS, so a
/// hidden WKWebView loads the page and injected JavaScript extracts the
/// stream candidates the page itself exposes (Open Graph / Twitter player
/// meta tags, media elements, JSON-LD contentUrl). Direct media links
/// resolve immediately without any webview.
@MainActor
final class Resolver: NSObject, ObservableObject, WKNavigationDelegate {
    static let mediaExtensions: Set<String> = ["mp4", "webm", "mov", "m4v", "mp3", "m4a", "aac", "ogg", "m3u8", "mpd"]
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private var webView: WKWebView?
    private var continuation: CheckedContinuation<PageResult, Never>?
    private var finished = false
    private var pageURL: URL?

    /// True when the URL points straight at a media file or manifest.
    static func isDirectMedia(_ url: URL) -> Bool {
        mediaExtensions.contains(url.pathExtension.lowercased())
    }

    nonisolated static func kind(for url: URL) -> MediaKind {
        switch url.pathExtension.lowercased() {
        case "m3u8", "mpd": return .manifest
        case "mp3", "m4a", "aac", "ogg": return .audio
        case "mp4", "webm", "mov", "m4v": return .video
        default: return .file
        }
    }

    /// Honesty gate, applied to every candidate the page exposes: only real
    /// media is ever offered. The page's own URL is never a candidate (a
    /// watch page is not a file), blob:/data: pseudo-URLs cannot be
    /// downloaded, anything without a media extension or a manifest
    /// extension is dropped, and UUID/garbage-named items are dropped
    /// unless they are manifests (signed CDN segment URLs are plumbing,
    /// not content the user asked for).
    nonisolated static func isRealMediaCandidate(_ url: URL, pageURL: URL?) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        if let pageURL, url.absoluteString == pageURL.absoluteString { return false }
        let ext = url.pathExtension.lowercased()
        guard mediaExtensions.contains(ext) else { return false }
        if ext != "m3u8" && ext != "mpd" {
            let stem = url.deletingPathExtension().lastPathComponent.lowercased()
            let hex = CharacterSet(charactersIn: "0123456789abcdef-")
            if stem.count >= 32, stem.unicodeScalars.allSatisfy({ hex.contains($0) }) { return false }
        }
        return true
    }

    func resolve(_ url: URL) async -> PageResult {
        if Self.isDirectMedia(url) {
            var c = StreamCandidate(url: url, kind: Self.kind(for: url), label: url.lastPathComponent, priority: 5)
            c.isMainContent = true
            return PageResult(title: url.lastPathComponent, candidates: [c])
        }
        // Never stack hidden webviews: a resolve that is somehow still in
        // flight is finished (and its webview torn down) before a new one.
        if !finished, continuation != nil { finish(with: PageResult()) }
        tearDownWebView()
        pageURL = url
        return await withCheckedContinuation { cont in
            continuation = cont
            finished = false
            let config = WKWebViewConfiguration()
            config.allowsInlineMediaPlayback = true
            let wv = WKWebView(frame: CGRect(x: -2000, y: -2000, width: 800, height: 600), configuration: config)
            wv.customUserAgent = Self.userAgent
            wv.navigationDelegate = self
            webView = wv
            // Off-screen but inside the hierarchy, so the page really loads.
            if let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }) ?? UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first?.windows.first {
                window.addSubview(wv)
            }
            wv.load(URLRequest(url: url))
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                // Timeout path: finish() tears the hidden webview down, so
                // nothing of the resolver stays in the window afterwards.
                self?.finish(with: PageResult())
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Give late scripts a moment to populate the media tags, then extract.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await self?.extract()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(with: PageResult())
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(with: PageResult())
    }

    // MARK: - Extraction

    private func extract() async {
        guard let wv = webView, !finished else { return }
        let js = Self.extractionJS
        wv.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            var page = PageResult()
            if let json = result as? String,
               let data = json.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                page.title = (parsed["title"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let image = parsed["image"] as? String, !image.isEmpty {
                    page.thumbnailURL = URL(string: image)
                }
                for item in (parsed["candidates"] as? [[String: Any]]) ?? [] {
                    guard let s = item["url"] as? String, let u = URL(string: s) else { continue }
                    // Honesty gate: only real media survives — the page
                    // itself and non-media URLs never become candidates.
                    guard Self.isRealMediaCandidate(u, pageURL: self.pageURL) else { continue }
                    let source = item["source"] as? String ?? "media"
                    let priority = ["og", "twitter"].contains(source) ? 3 : (source == "jsonld" ? 2 : 1)
                    var candidate = StreamCandidate(
                        url: u,
                        kind: Self.kind(for: u),
                        label: source,
                        priority: priority,
                        referer: self.pageURL?.absoluteString
                    )
                    candidate.thumbnailURL = page.thumbnailURL
                    page.candidates.append(candidate)
                }
            }
            page.candidates = Ranker.rank(page.candidates)
            self.finish(with: page)
        }
    }

    private func finish(with result: PageResult) {
        guard !finished else { return }
        finished = true
        tearDownWebView()
        continuation?.resume(returning: result)
        continuation = nil
    }

    /// The hidden resolver webview lives in the key window (above every
    /// tab) while a page loads, so teardown is unconditional: stop, detach
    /// the delegate, and remove it from its superview. Called on finish,
    /// on timeout (via finish), on failure, and before any new resolve.
    private func tearDownWebView() {
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
    }

    /// Runs in the page; returns a JSON string of every candidate the page exposes.
    static let extractionJS = """
    (function() {
      const out = [];
      const seen = new Set();
      function add(url, source) {
        if (!url) return;
        try { url = new URL(url, document.baseURI).href; } catch (e) { return; }
        if (seen.has(url)) return;
        seen.add(url);
        out.push({url: url, source: source});
      }
      const ogv = document.querySelector('meta[property="og:video:secure_url"], meta[property="og:video"]');
      if (ogv) add(ogv.content, 'og');
      const oga = document.querySelector('meta[property="og:audio"]');
      if (oga) add(oga.content, 'og');
      const tw = document.querySelector('meta[name="twitter:player:stream"]');
      if (tw) add(tw.content, 'twitter');
      document.querySelectorAll('script[type="application/ld+json"]').forEach(function(s) {
        try {
          const d = JSON.parse(s.textContent);
          (Array.isArray(d) ? d : [d]).forEach(function(it) {
            if (it && it.contentUrl) add(it.contentUrl, 'jsonld');
          });
        } catch (e) {}
      });
      document.querySelectorAll('video, audio').forEach(function(m) {
        if (m.currentSrc || m.src) add(m.currentSrc || m.src, 'media');
        m.querySelectorAll('source').forEach(function(s) { if (s.src) add(s.src, 'media'); });
      });
      const ogt = document.querySelector('meta[property="og:title"]');
      const ogi = document.querySelector('meta[property="og:image"]');
      return JSON.stringify({
        title: (ogt && ogt.content) || document.title || '',
        image: (ogi && ogi.content) || '',
        candidates: out
      });
    })()
    """
}
