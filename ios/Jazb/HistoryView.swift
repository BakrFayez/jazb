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
                HStack(spacing: 6) {
                    Text(entry.date, style: .date)
                    if entry.fileSize > 0 {
                        Text("· \(ByteCountFormatter.string(fromByteCount: entry.fileSize, countStyle: .file))")
                    }
                }
                .font(AppFont.caption())
                .foregroundColor(.jazbSecondary)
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
}

/// Video entries get a real frame via AVAssetImageGenerator; everything else
/// gets the styled gold-on-black placeholder.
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
        .task { image = await Self.generate(entry) }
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
