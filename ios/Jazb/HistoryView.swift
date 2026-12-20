import SwiftUI
import AVKit
import AVFoundation

/// Completed downloads: thumbnails (generated from the file itself), in-app
/// playback, sharing, and deletion of file + entry together.
struct HistoryView: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var history: HistoryStore
    @State private var playing: HistoryEntry?

    var body: some View {
        NavigationStack {
            Group {
                if history.entries.isEmpty {
                    VStack(spacing: 12) {
                        JazbMark(size: 64)
                        Text(language.t("history_empty"))
                            .font(AppFont.body())
                            .foregroundColor(.jazbSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(history.entries) { entry in
                            row(entry)
                        }
                        .onDelete { offsets in
                            offsets.map { history.entries[$0] }.forEach { history.remove($0) }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color.jazbBackground)
            .navigationTitle(language.t("tab_history"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $playing) { entry in
                if let url = entry.fileURL {
                    VideoPlayer(player: AVPlayer(url: url))
                        .ignoresSafeArea()
                        .preferredColorScheme(.dark)
                }
            }
        }
    }

    private func row(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 12) {
            ThumbnailView(entry: entry)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(AppFont.font(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                if let host = URL(string: entry.sourceURL)?.host, !host.isEmpty {
                    Text(host)
                        .font(AppFont.caption())
                        .foregroundColor(.jazbSecondary)
                        .lineLimit(1)
                }
                // One compact line — date and size never wrap.
                Text(metaLine(entry))
                    .font(AppFont.caption())
                    .foregroundColor(.jazbSecondary)
                    .lineLimit(1)
                Text(language.t(entry.status == .failed ? "status_failed" : "status_completed"))
                    .font(AppFont.caption())
                    .foregroundColor(entry.status == .failed ? .red : .jazbGold)
                if let note = entry.note {
                    Text(language.t(note))
                        .font(AppFont.caption(11))
                        .foregroundColor(.jazbSecondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            if entry.status != .failed, entry.fileURL != nil {
                Button {
                    playing = entry
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.jazbGold)
                }
                .buttonStyle(.plain)
                if let url = entry.fileURL {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18))
                            .foregroundColor(.jazbGold)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.jazbCard)
    }

    /// "20 Dec 2026 · 12.4 MB" as a single string, so the row's meta line
    /// truncates instead of wrapping onto extra lines.
    private func metaLine(_ entry: HistoryEntry) -> String {
        var parts = [entry.date.formatted(date: .abbreviated, time: .omitted)]
        if entry.fileSize > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: entry.fileSize, countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }
}

/// Thumbnails, in honesty order: the content's real artwork first
/// (YouTube thumbnail, or the page's og:image captured at resolve time,
/// disk-cached), then a real frame generated from the downloaded video,
/// and only when neither exists the gold-arrow placeholder.
struct ThumbnailView: View {
    let entry: HistoryEntry
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.jazbBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.jazbStroke, lineWidth: 1)
                )
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 84, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Image(systemName: entry.kind == .audio ? "music.note" : "arrow.down")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.jazbGold)
            }
        }
        .frame(width: 84, height: 52)
        .task { image = await Self.loadThumbnail(entry) }
    }

    private static func loadThumbnail(_ entry: HistoryEntry) async -> UIImage? {
        if let remote = remoteThumbnailURL(entry),
           let artwork = await ThumbnailLoader.load(remote) {
            return artwork
        }
        return await generate(entry)
    }

    private static func remoteThumbnailURL(_ entry: HistoryEntry) -> URL? {
        if let stored = entry.thumbnailURL, let url = URL(string: stored) { return url }
        if let source = URL(string: entry.sourceURL),
           let videoID = YouTubeEngine.videoID(from: source) {
            return YouTubeEngine.thumbnailURL(videoID: videoID)
        }
        return nil
    }

    private static func generate(_ entry: HistoryEntry) async -> UIImage? {
        guard entry.kind == .video || entry.kind == .manifest,
              let url = entry.fileURL else { return nil }
        return await Task.detached(priority: .utility) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 336, height: 208)
            if let cg = try? generator.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil) {
                return UIImage(cgImage: cg)
            }
            return nil
        }.value
    }
}

/// Remote-artwork loader with a small disk cache (Caches/JazbThumbs), so
/// history thumbnails download once and are instant afterwards. The cache
/// key is an FNV-1a hash of the URL — deterministic across launches,
/// unlike String.hashValue.
enum ThumbnailLoader {
    static func load(_ url: URL) async -> UIImage? {
        let file = cacheDir.appendingPathComponent(cacheKey(url))
        if let data = try? Data(contentsOf: file), let cached = UIImage(data: data) {
            return cached
        }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic])
        return image
    }

    private static var cacheDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JazbThumbs", isDirectory: true)
    }

    private static func cacheKey(_ url: URL) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in url.absoluteString.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return String(hash, radix: 16) + ".img"
    }
}
