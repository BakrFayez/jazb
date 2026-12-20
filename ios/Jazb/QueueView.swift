import SwiftUI

/// Live download queue: progress, pause/resume (where URLSession allows),
/// and cancel for every active item.
struct QueueView: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        NavigationStack {
            Group {
                if downloads.active.isEmpty {
                    VStack(spacing: 12) {
                        JazbMark(size: 64)
                        Text(language.t("queue_empty"))
                            .font(AppFont.body())
                            .foregroundColor(.jazbSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(downloads.active) { item in
                        row(item)
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color.jazbBackground)
            .navigationTitle(language.t("tab_queue"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ item: ActiveDownload) -> some View {
        let failed = item.status == .failed
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: item.isHLS ? "list.bullet.rectangle" : "arrow.down.doc")
                    .foregroundColor(failed ? .red : .jazbGold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(AppFont.font(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if let host = item.sourceURL.host, !host.isEmpty {
                        Text(host)
                            .font(AppFont.caption())
                            .foregroundColor(.jazbSecondary)
                            .lineLimit(1)
                    }
                    if failed {
                        Text(language.t("status_failed"))
                            .font(AppFont.caption())
                            .foregroundColor(.red)
                        if let reason = item.failureReasonKey {
                            Text(language.t(reason))
                                .font(AppFont.caption())
                                .foregroundColor(.jazbSecondary)
                                .lineLimit(2)
                        }
                    } else {
                        Text(language.t(item.status == .paused ? "paused" : "downloading"))
                            .font(AppFont.caption())
                            .foregroundColor(.jazbSecondary)
                    }
                }
                Spacer()
                if !failed {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(AppFont.font(size: 13, weight: .semibold))
                        .foregroundColor(.jazbGold)
                }
            }
            if !failed {
                ProgressView(value: item.progress)
                    .tint(.jazbGold)
                HStack(spacing: 16) {
                    if item.status == .paused {
                        Button(language.t("resume")) { downloads.resume(item) }
                            .font(AppFont.font(size: 13, weight: .semibold))
                            .foregroundColor(.jazbGold)
                    } else {
                        Button(language.t("pause")) { downloads.pause(item) }
                            .font(AppFont.font(size: 13, weight: .semibold))
                            .foregroundColor(.jazbGold)
                    }
                    Button(language.t("cancel"), role: .destructive) { downloads.cancel(item) }
                        .font(AppFont.font(size: 13, weight: .semibold))
                }
            } else {
                Button(language.t("delete"), role: .destructive) { downloads.cancel(item) }
                    .font(AppFont.font(size: 13, weight: .semibold))
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.jazbCard)
    }
}
