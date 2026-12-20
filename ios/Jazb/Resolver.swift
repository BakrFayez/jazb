import Foundation
import WebKit
import UIKit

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
    private var continuation: CheckedContinuation<[StreamCandidate], Never>?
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

    func resolve(_ url: URL) async -> [StreamCandidate] {
        if Self.isDirectMedia(url) {
            var c = StreamCandidate(url: url, kind: Self.kind(for: url), label: url.lastPathComponent, priority: 5)
            c.isMainContent = true
            return [c]
        }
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
                self?.finish(with: [])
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
        finish(with: [])
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(with: [])
    }

    // MARK: - Extraction

    private func extract() async {
        guard let wv = webView, !finished else { return }
        let js = Self.extractionJS
        wv.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            var candidates: [StreamCandidate] = []
            if let json = result as? String,
               let data = json.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let raw = parsed["candidates"] as? [[String: Any]] {
                for item in raw {
                    guard let s = item["url"] as? String, let u = URL(string: s) else { continue }
                    let source = item["source"] as? String ?? "media"
                    let priority = ["og", "twitter"].contains(source) ? 3 : (source == "jsonld" ? 2 : 1)
                    candidates.append(StreamCandidate(
                        url: u,
                        kind: Self.kind(for: u),
                        label: source,
                        priority: priority,
                        referer: self.pageURL?.absoluteString
                    ))
                }
            }
            self.finish(with: Ranker.rank(candidates))
        }
    }

    private func finish(with candidates: [StreamCandidate]) {
        guard !finished else { return }
        finished = true
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
        continuation?.resume(returning: candidates)
        continuation = nil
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
      return JSON.stringify({title: document.title, candidates: out});
    })()
    """
}
