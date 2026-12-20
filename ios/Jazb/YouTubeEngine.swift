import Foundation

/// Native YouTube engine — pure Swift, no external processes, no embedded
/// Python, no yt-dlp. For a YouTube URL it asks the Innertube player API
/// (the same endpoint the official apps use) with built-in client identities
/// (IOS first, then ANDROID), and turns `streamingData` into the app's
/// normal stream candidates:
///
/// - Progressive MP4 formats (muxed video+audio) are offered directly.
/// - When the best adaptive MP4 (AVC) video beats the best progressive, the
///   adaptive video + best AAC audio pair is offered as one choice and
///   remuxed into a single MP4 after download (DownloadManager).
///
/// Candidates carry the minting client's User-Agent and the watch page
/// URL: googlevideo expects the same agent on the stream downloads, and
/// the page URL lets the download manager re-resolve once when a stream
/// URL is refused (403) mid-download.
/// - "MP3 — audio only" runs the LAME pipeline on the chosen stream's audio.
///
/// Ciphered formats are deciphered best-effort (see SignatureDecipher).
/// Anything the engine cannot make downloadable — token-gated or
/// non-OK playability responses, DRM, live streams — returns nil and the
/// app falls back to the webview resolver / built-in browser. It never
/// fabricates a result, and it is NOT equivalent to yt-dlp: YouTube changes
/// its server behavior without notice, so this is best-effort by design.
final class YouTubeEngine {
    struct Result {
        var title: String
        var candidates: [StreamCandidate]
    }

    private struct Format {
        var itag: Int
        var url: URL?
        var cipher: String?
        var mimeType: String
        var qualityLabel: String?
        var height: Int
        var bitrate: Int64
        var contentLength: Int64?
        var hasVideo: Bool
        var hasAudio: Bool
    }

    private struct Client {
        var name: String
        var version: String
        var key: String
        var userAgent: String
        var clientNumber: String
        var extra: [String: Any]
    }

    /// Public Innertube keys/identities shipped inside the official apps.
    ///
    /// MAINTENANCE: these client identities ROT. YouTube retires client
    /// versions without notice; once retired, the player API answers
    /// HTTP 400 and this engine silently declines to the browser fallback.
    /// The pair below was verified live on 2026-12-20 (status OK, direct
    /// URLs, no cipher) after the previous 19.09.x pair died exactly that
    /// way. Re-verify and bump them periodically — a dead pair looks like
    /// "the engine finds nothing", not like an error.
    private static let clients: [Client] = [
        Client(name: "IOS", version: "20.10.4",
               key: "AIzaSyB-63vPrdThhKuerbB2N_l7Kwwcxj6yUAc",
               userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_5 like Mac OS X;)",
               clientNumber: "5",
               extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2",
                       "osName": "iPhone", "osVersion": "18.5.22F76"]),
        Client(name: "ANDROID", version: "20.10.38",
               key: "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w",
               userAgent: "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip",
               clientNumber: "3",
               extra: ["androidSdkVersion": 34])
    ]

    private let decipherer = SignatureDecipher()

    // MARK: - URL recognition

    static func isYouTube(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "youtu.be"
            || host == "youtube.com" || host.hasSuffix(".youtube.com")
            || host == "youtube-nocookie.com" || host.hasSuffix(".youtube-nocookie.com")
    }

    static func videoID(from url: URL) -> String? {
        guard isYouTube(url) else { return nil }
        let host = url.host?.lowercased() ?? ""
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if host == "youtu.be" {
            let id = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return id.isEmpty ? nil : id
        }
        if let v = comps?.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty {
            return v
        }
        let parts = url.path.split(separator: "/").map(String.init)
        if parts.count >= 2, ["shorts", "embed", "live", "v"].contains(parts[0]) {
            return parts[1]
        }
        return nil
    }

    // MARK: - Resolution

    func resolve(url: URL) async -> Result? {
        guard let videoID = Self.videoID(from: url) else { return nil }
        for client in Self.clients {
            if let result = await resolve(videoID: videoID, client: client, pageURL: url) {
                return result
            }
        }
        return nil
    }

    private func resolve(videoID: String, client: Client, pageURL: URL) async -> Result? {
        guard let endpoint = URL(string: "https://youtubei.googleapis.com/youtubei/v1/player?key=\(client.key)&prettyPrint=false") else { return nil }
        var clientBody: [String: Any] = [
            "clientName": client.name,
            "clientVersion": client.version,
            "hl": "en",
            "gl": "US"
        ]
        for (k, v) in client.extra { clientBody[k] = v }
        let body: [String: Any] = [
            "videoId": videoID,
            "context": ["client": clientBody],
            "playbackContext": ["contentPlaybackContext": ["vis": 0, "splay": false, "lactMilliseconds": "-1"]],
            "racyCheckOk": true,
            "contentCheckOk": true
        ]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.clientNumber, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // Playability gate: anything but OK (LOGIN_REQUIRED, UNPLAYABLE,
        // LIVE_STREAM_OFFLINE, DRM…) declines to the fallback.
        let playability = (json["playabilityStatus"] as? [String: Any])?["status"] as? String
        guard playability == "OK" else { return nil }

        guard let streaming = json["streamingData"] as? [String: Any] else { return nil }
        let details = json["videoDetails"] as? [String: Any]
        let title = details?["title"] as? String ?? "YouTube"
        let duration = (details?["lengthSeconds"] as? String).flatMap(Double.init)

        var formats: [Format] = []
        for raw in (streaming["formats"] as? [[String: Any]]) ?? [] {
            if let f = await usableFormat(raw, videoID: videoID) { formats.append(f) }
        }
        for raw in (streaming["adaptiveFormats"] as? [[String: Any]]) ?? [] {
            if let f = await usableFormat(raw, videoID: videoID) { formats.append(f) }
        }
        guard !formats.isEmpty else { return nil }

        var candidates: [StreamCandidate] = []

        // Progressive MP4 (muxed) — offered directly, best first.
        let progressive = formats
            .filter { $0.hasVideo && $0.hasAudio && $0.mimeType.hasPrefix("video/mp4") }
            .sorted { $0.height > $1.height }
        for f in progressive {
            candidates.append(makeCandidate(format: f, title: title, duration: duration, videoID: videoID,
                                            client: client, pageURL: pageURL))
        }

        // Adaptive pair — only when it beats the best progressive height.
        let adaptiveVideo = formats
            .filter { $0.hasVideo && !$0.hasAudio && $0.mimeType.hasPrefix("video/mp4") && $0.mimeType.contains("avc1") }
            .sorted { $0.height > $1.height }
            .first
        let bestAudio = formats
            .filter { !$0.hasVideo && $0.hasAudio && $0.mimeType.hasPrefix("audio/mp4") }
            .sorted { $0.bitrate > $1.bitrate }
            .first
        if let video = adaptiveVideo, let audio = bestAudio,
           video.height > (progressive.first?.height ?? 0), let videoURL = video.url, let audioURL = audio.url {
            var c = StreamCandidate(url: videoURL, kind: .video,
                                    label: "youtube", priority: 4,
                                    duration: duration, transferSize: (video.contentLength ?? 0) + (audio.contentLength ?? 0),
                                    referer: "https://www.youtube.com/watch?v=\(videoID)")
            c.displayTitle = "\(video.qualityLabel ?? "\(video.height)p") MP4"
            c.audioCompanion = audioURL
            c.audioCompanionSize = audio.contentLength
            c.userAgent = client.userAgent
            c.pageURL = pageURL
            c.thumbnailURL = Self.thumbnailURL(videoID: videoID)
            candidates.insert(c, at: 0)
        }

        guard !candidates.isEmpty else { return nil }
        return Result(title: title, candidates: Ranker.rank(candidates))
    }

    private func makeCandidate(format f: Format, title: String, duration: Double?, videoID: String,
                               client: Client, pageURL: URL) -> StreamCandidate {
        var c = StreamCandidate(url: f.url!, kind: .video, label: "youtube",
                                priority: 4, duration: duration, transferSize: f.contentLength,
                                referer: nil)
        c.displayTitle = "\(f.qualityLabel ?? "\(f.height)p") MP4"
        c.userAgent = client.userAgent
        c.pageURL = pageURL
        c.thumbnailURL = Self.thumbnailURL(videoID: videoID)
        return c
    }

    /// The video's public thumbnail, used by the queue/history rows.
    static func thumbnailURL(videoID: String) -> URL? {
        URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg")
    }

    /// Turns a raw API format into a usable one, resolving its URL —
    /// directly when present, via the signature decipherer when ciphered.
    private func usableFormat(_ raw: [String: Any], videoID: String) async -> Format? {
        let mime = raw["mimeType"] as? String ?? ""
        let codecs = mime
        var format = Format(
            itag: raw["itag"] as? Int ?? 0,
            url: nil,
            cipher: nil,
            mimeType: mime,
            qualityLabel: raw["qualityLabel"] as? String,
            height: raw["height"] as? Int ?? 0,
            bitrate: (raw["bitrate"] as? NSNumber)?.int64Value ?? 0,
            contentLength: (raw["contentLength"] as? String).flatMap(Int64.init),
            hasVideo: mime.hasPrefix("video/") || codecs.contains("avc1") || codecs.contains("vp9") || codecs.contains("av01"),
            hasAudio: codecs.contains("mp4a") || codecs.contains("opus") || mime.hasPrefix("audio/")
        )
        if let urlString = raw["url"] as? String, let u = URL(string: urlString) {
            format.url = u
            return format
        }
        if let cipher = raw["signatureCipher"] as? String ?? raw["cipher"] as? String {
            format.cipher = cipher
            return await decipher(format: format, videoID: videoID)
        }
        return nil
    }

    private func decipher(format: Format, videoID: String) async -> Format? {
        guard let cipher = format.cipher,
              let comps = URLComponents(string: "?" + cipher),
              let items = comps.queryItems,
              let s = items.first(where: { $0.name == "s" })?.value,
              let base = items.first(where: { $0.name == "url" })?.value,
              let baseURL = URL(string: base) else { return nil }
        let sp = items.first(where: { $0.name == "sp" })?.value ?? "signature"
        guard let signature = await decipherer.decipher(signature: s, videoID: videoID),
              var final = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { return nil }
        var query = final.queryItems ?? []
        query.append(URLQueryItem(name: sp, value: signature))
        final.queryItems = query
        var out = format
        out.url = final.url
        return out.url == nil ? nil : out
    }
}
