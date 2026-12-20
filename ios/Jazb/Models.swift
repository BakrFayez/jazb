import Foundation

/// Media kinds the iOS engine can surface, mirroring the other Jazb versions.
enum MediaKind: String, Codable {
    case video
    case audio
    case manifest   // HLS (.m3u8) or DASH (.mpd) playlist
    case file       // any other direct file
}

/// A stream candidate produced by the resolver or the built-in browser.
struct StreamCandidate: Identifiable {
    let id = UUID()
    var url: URL
    var kind: MediaKind
    /// Human label: source tag (og:video, media element…), file name, or host.
    var label: String
    /// Extraction source priority: og:/twitter meta = 3, JSON-LD = 2, media element = 1, resource log = 0.
    var priority: Int = 0
    var duration: Double? = nil      // seconds, when the page exposes it
    var transferSize: Int64? = nil   // bytes, when the performance log exposes it
    var referer: String? = nil
    var cookieHeader: String? = nil
    var isMainContent: Bool = false
    /// Optional display name (e.g. "720p MP4" from the YouTube engine);
    /// when nil the row falls back to the URL's last path component.
    var displayTitle: String? = nil
    /// Adaptive-streaming audio companion (YouTube): for "Video" the manager
    /// downloads it after the video leg and remuxes both into one MP4;
    /// for "MP3 — audio only" it downloads the companion alone.
    var audioCompanion: URL? = nil
    /// The companion's byte size when the engine knows it (progress totals).
    var audioCompanionSize: Int64? = nil
    /// Engine streams only: the User-Agent of the client that minted the
    /// stream URLs. googlevideo expects the same agent on the downloads,
    /// and its presence marks the candidate for the chunked downloader.
    var userAgent: String? = nil
    /// Engine streams only: the page the streams were resolved from, kept
    /// so a refused (403) stream URL can be re-resolved once for a fresh one.
    var pageURL: URL? = nil
    /// Artwork for the content (YouTube thumbnail, or the page's og:image),
    /// carried into the history entry when the download completes.
    var thumbnailURL: URL? = nil

    /// Very short items are almost never the requested content.
    var possibleAd: Bool {
        if let d = duration { return d > 0 && d < 20 }
        return false
    }

    var kindBadge: String {
        // The chip follows the candidate's KIND, never just the URL: engine
        // stream URLs are extensionless, and a .video candidate must not be
        // downgraded to "FILE" because its URL carries no extension.
        let ext = url.pathExtension.uppercased()
        switch kind {
        case .manifest:
            return url.pathExtension.lowercased() == "mpd" ? "DASH" : "HLS"
        case .audio:
            return ext.isEmpty ? "AUDIO" : ext
        case .video:
            if !ext.isEmpty { return ext }
            return displayTitle?.contains("MP4") == true ? "MP4" : "VIDEO"
        case .file:
            return ext.isEmpty ? "FILE" : ext
        }
    }
}

/// Ranking shared by the resolver and the built-in browser:
/// manifests and explicitly-tagged main sources first, then longer/larger items;
/// very short items sink (they are usually ads or previews).
enum Ranker {
    static func rank(_ input: [StreamCandidate]) -> [StreamCandidate] {
        var seen = Set<String>()
        var list = input.filter { seen.insert($0.url.absoluteString).inserted }
        func score(_ c: StreamCandidate) -> Double {
            var s = Double(c.priority) * 1000
            if c.kind == .manifest { s += 5000 }
            if let d = c.duration {
                if d >= 120 { s += 800 } else if d >= 30 { s += 300 } else if d > 0 && d < 20 { s -= 2000 }
            }
            if let b = c.transferSize { s += min(Double(b) / 1_000_000, 500) }
            return s
        }
        list.sort { score($0) > score($1) }
        if !list.isEmpty { list[0].isMainContent = true }
        return list
    }
}

enum DownloadFormat: String, Codable {
    case video
    case audioOnly   // encoded to a real MP3 by the bundled LAME pipeline (MP3Encoder)
}

enum DownloadStatus: String, Codable {
    case queued
    case downloading
    case paused
    case completed
    case failed
    case playableOnly   // HLS kept in the system asset store; MP4 export was not possible
}

/// One finished (or failed) item in the history store.
struct HistoryEntry: Identifiable, Codable {
    var id = UUID()
    var title: String
    var sourceURL: String
    /// File name inside Documents/Downloads (nil when the item lives elsewhere).
    var fileName: String? = nil
    /// Absolute path for playableOnly HLS assets kept outside Downloads.
    var playablePath: String? = nil
    var kind: MediaKind
    var status: DownloadStatus
    var date: Date = Date()
    var fileSize: Int64 = 0
    /// L10n key of an explanatory note (e.g. "note_playable_only"), if any.
    var note: String? = nil
    /// Remote artwork URL (YouTube thumbnail / og:image), if the source
    /// exposed one. Optional so history files written by 1.0 still decode.
    var thumbnailURL: String? = nil

    var fileURL: URL? {
        if let fileName { return AppFiles.downloadsDir.appendingPathComponent(fileName) }
        if let playablePath { return URL(fileURLWithPath: playablePath) }
        return nil
    }
}

/// Filesystem locations used across the app.
enum AppFiles {
    static var documentsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var downloadsDir: URL {
        let dir = documentsDir.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var supportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Strip characters iOS/Files dislike and cap the length, keeping the extension.
    static func sanitized(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\?%*:|\"<>")
        var cleaned = name.components(separatedBy: bad).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { cleaned = "Jazb" }
        if cleaned.count > 120 {
            let ext = (cleaned as NSString).pathExtension
            let stem = (cleaned as NSString).deletingPathExtension
            cleaned = String(stem.prefix(ext.isEmpty ? 120 : 116)) + (ext.isEmpty ? "" : "." + ext)
        }
        return cleaned
    }

    /// A collision-free URL inside Downloads for the given file name.
    static func uniqueURL(for fileName: String) -> URL {
        var candidate = downloadsDir.appendingPathComponent(fileName)
        if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        let stem = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = downloadsDir.appendingPathComponent(ext.isEmpty ? "\(stem) (\(n))" : "\(stem) (\(n)).\(ext)")
            n += 1
        }
        return candidate
    }
}
