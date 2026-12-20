import SwiftUI
import WebKit

/// The built-in browser: a WKWebView that watches what the page plays and
/// collects downloadable streams — performance-log resource URLs, media
/// elements (via an injected scanner), and navigations that turn out to be
/// downloads. Popup windows are refused, matching the rest of the family.
/// Collected candidates are ranked exactly like the resolver's.
final class BrowserManager: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var candidates: [StreamCandidate] = []
    @Published var currentURL: URL?
    @Published var pageTitle: String = ""
    @Published var isLoading = false

    let webView: WKWebView
    private var pollTimer: Timer?
    private var found: [String: StreamCandidate] = [:]
    /// The current page's og:image, stamped onto its candidates so history
    /// rows can show real artwork.
    private var pageImageURL: URL?

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: .zero, configuration: config)
        webView = wv
        super.init()
        wv.navigationDelegate = self
        wv.uiDelegate = self
        wv.customUserAgent = Resolver.userAgent
        wv.allowsBackForwardNavigationGestures = true
        // Injected scanner: keeps window.__jazbCollect() available on every page.
        let script = WKUserScript(source: Self.scannerJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        wv.configuration.userContentController.addUserScript(script)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    func load(_ url: URL) {
        webView.load(URLRequest(url: url))
    }

    func loadAddress(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true {
            load(url)
        } else if let url = URL(string: "https://" + trimmed), trimmed.contains(".") {
            load(url)
        } else {
            let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            load(URL(string: "https://duckduckgo.com/?q=" + query)!)
        }
    }

    // MARK: - Collection

    private func poll() {
        webView.evaluateJavaScript("window.__jazbCollect ? window.__jazbCollect() : '[]'") { [weak self] result, _ in
            guard let self, let json = result as? String,
                  let data = json.data(using: .utf8),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
            var changed = false
            for item in raw {
                guard let s = item["url"] as? String, let u = URL(string: s) else { continue }
                if self.found[s] == nil {
                    var c = StreamCandidate(url: u, kind: Resolver.kind(for: u), label: "browser",
                                            priority: 1, referer: self.currentURL?.absoluteString)
                    c.thumbnailURL = self.pageImageURL
                    c.duration = item["duration"] as? Double
                    if let size = item["transferSize"] as? Int64, size > 0 { c.transferSize = size }
                    self.found[s] = c
                    changed = true
                }
            }
            if changed { self.publish() }
        }
    }

    private func addCandidate(_ url: URL) {
        let key = url.absoluteString
        guard found[key] == nil else { return }
        var c = StreamCandidate(url: url, kind: Resolver.kind(for: url), label: "browser",
                                priority: 1, referer: currentURL?.absoluteString)
        c.thumbnailURL = pageImageURL
        found[key] = c
        publish()
    }

    private func publish() {
        attachCookies(to: Array(found.values)) { [weak self] enriched in
            guard let self else { return }
            DispatchQueue.main.async {
                self.candidates = Ranker.rank(enriched)
            }
        }
    }

    /// Best-effort: hand the page's cookies to the download engine so
    /// session-gated CDNs accept the download request.
    private func attachCookies(to list: [StreamCandidate], completion: @escaping ([StreamCandidate]) -> Void) {
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
            var out = list
            for i in out.indices {
                guard let host = out[i].url.host else { continue }
                let matching = cookies.filter { host == $0.domain || host.hasSuffix("." + $0.domain) || $0.domain.hasSuffix(host) }
                if !matching.isEmpty {
                    out[i].cookieHeader = matching.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                }
            }
            completion(out)
        }
    }

    // MARK: - WKNavigationDelegate / WKUIDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        currentURL = webView.url
        pageTitle = webView.title ?? ""
        isLoading = false
        webView.evaluateJavaScript("document.querySelector('meta[property=\"og:image\"]')?.content || ''") { [weak self] result, _ in
            if let s = result as? String, !s.isEmpty {
                self?.pageImageURL = URL(string: s)
            }
        }
        poll()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }

    /// Popups are refused — no new windows, matching the family.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if Resolver.isDirectMedia(url) {
                addCandidate(url)
            } else {
                webView.load(navigationAction.request)
            }
        }
        return nil
    }

    /// A response the webview cannot render is a download — capture it as a candidate.
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !navigationResponse.canShowMIMEType, let url = navigationResponse.response.url {
            addCandidate(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    static let scannerJS = """
    window.__jazbCollect = function() {
      const urls = new Map();
      try {
        performance.getEntriesByType('resource').forEach(function(e) {
          if (/\\.(mp4|webm|mov|m4v|mp3|m4a|aac|m3u8|mpd)(\\?|#|$)/i.test(e.name)) {
            urls.set(e.name, {url: e.name, transferSize: e.transferSize || 0});
          }
        });
      } catch (e) {}
      document.querySelectorAll('video, audio').forEach(function(m) {
        const src = m.currentSrc || m.src;
        if (src) {
          urls.set(src, {url: src, duration: isFinite(m.duration) ? m.duration : 0,
                        transferSize: (urls.get(src) || {}).transferSize || 0});
        }
      });
      return JSON.stringify(Array.from(urls.values()));
    };
    """
}

struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// The browser screen: address bar, web view, and the found-media sheet.
struct BrowserScreen: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var downloads: DownloadManager
    @StateObject private var browser = BrowserManager()
    @State private var address = ""
    @State private var showMedia = false
    @State private var selected: StreamCandidate?
    @State private var showFormatChoice = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    TextField(language.t("address_placeholder"), text: $address)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { browser.loadAddress(address) }
                    Button(language.t("go")) { browser.loadAddress(address) }
                        .font(AppFont.font(size: 15, weight: .semibold))
                        .foregroundColor(.jazbGold)
                }
                .padding(10)
                .background(Color.jazbCard)

                WebViewContainer(webView: browser.webView)

                Button {
                    showMedia = true
                } label: {
                    HStack {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("\(language.t("found_media")) (\(browser.candidates.count))")
                            .font(AppFont.font(size: 15, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.up")
                    }
                    .foregroundColor(.jazbGold)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .background(Color.jazbCard)
            }
            .background(Color.jazbBackground)
            .navigationTitle(language.t("tab_browser"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showMedia) {
                mediaSheet
            }
            .confirmationDialog(language.t("choose_format"), isPresented: $showFormatChoice, titleVisibility: .visible) {
                Button(language.t("format_video")) { startSelected(.video) }
                Button(language.t("format_audio")) { startSelected(.audioOnly) }
                Button(language.t("cancel"), role: .cancel) {}
            }
        }
    }

    private var mediaSheet: some View {
        NavigationStack {
            Group {
                if browser.candidates.isEmpty {
                    VStack(spacing: 12) {
                        JazbMark(size: 64)
                        Text(language.t("browser_hint"))
                            .font(AppFont.body())
                            .foregroundColor(.jazbSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(browser.candidates) { candidate in
                        CandidateRow(candidate: candidate) {
                            selected = candidate
                            showFormatChoice = true
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color.jazbBackground)
            .navigationTitle(language.t("found_media"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func startSelected(_ format: DownloadFormat) {
        guard let candidate = selected else { return }
        // The page's real title when known; the host is only the fallback
        // (and still shows as the row subtitle in Queue/History).
        let title = browser.pageTitle.isEmpty
            ? (candidate.displayTitle ?? candidate.url.lastPathComponent)
            : browser.pageTitle
        downloads.start(candidate: candidate, title: title, format: format)
        selected = nil
        showMedia = false
    }
}

/// One stream candidate row, shared by New Download and the browser sheet.
struct CandidateRow: View {
    @EnvironmentObject var language: LanguageManager
    let candidate: StreamCandidate
    var onDownload: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: candidate.kind == .audio ? "music.note" : (candidate.kind == .manifest ? "list.bullet.rectangle" : "film"))
                .foregroundColor(.jazbGold)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(candidate.displayTitle ?? (candidate.url.lastPathComponent.isEmpty ? candidate.url.host ?? candidate.url.absoluteString : candidate.url.lastPathComponent))
                    .font(AppFont.font(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Badge(text: candidate.kindBadge, gold: false)
                    if candidate.isMainContent {
                        Badge(text: language.t("main_content"), gold: true)
                    }
                    if candidate.possibleAd {
                        Badge(text: language.t("possible_ad"), gold: false)
                    }
                    if let d = candidate.duration, d > 0 {
                        Text(DurationFormatter.string(from: d))
                            .font(AppFont.caption())
                            .foregroundColor(.jazbSecondary)
                    }
                    if let size = candidate.transferSize, size > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                            .font(AppFont.caption())
                            .foregroundColor(.jazbSecondary)
                    }
                }
                Text(candidate.url.host ?? "")
                    .font(AppFont.caption())
                    .foregroundColor(.jazbSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                onDownload()
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.jazbGold)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.jazbCard)
    }
}

struct Badge: View {
    let text: String
    let gold: Bool
    var body: some View {
        Text(text)
            .font(AppFont.caption(10))
            .fontWeight(.semibold)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(gold ? Color.jazbGold : Color.jazbStroke)
            .foregroundColor(gold ? .black : .jazbSecondary)
            .clipShape(Capsule())
    }
}

enum DurationFormatter {
    static func string(from seconds: Double) -> String {
        let s = Int(seconds.rounded())
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
