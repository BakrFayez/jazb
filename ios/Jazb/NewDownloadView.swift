import SwiftUI
import UIKit

/// Paste-a-link flow: direct media links resolve instantly; page links go
/// through the hidden-webview resolver. Picking a candidate asks the family
/// question — Video, or MP3 (audio only).
struct NewDownloadView: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var downloads: DownloadManager
    @StateObject private var resolver = Resolver()

    @State private var linkText = ""
    @State private var isResolving = false
    @State private var candidates: [StreamCandidate] = []
    @State private var pageTitle = ""
    @State private var errorKey: String?
    @State private var selected: StreamCandidate?
    @State private var showFormatChoice = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        TextField(language.t("paste_link"), text: $linkText)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                        Button(language.t("paste")) {
                            if let s = UIPasteboard.general.string { linkText = s }
                        }
                        .font(AppFont.font(size: 14, weight: .semibold))
                        .foregroundColor(.jazbGold)
                        // Never let the text field squeeze the button out
                        // of view (in RTL it was clipped inside the field).
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    }
                    Button {
                        Task { await resolve() }
                    } label: {
                        HStack {
                            if isResolving { ProgressView().tint(.black) }
                            Text(language.t(isResolving ? "fetching" : "fetch"))
                                .font(AppFont.font(size: 16, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.jazbGold)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(isResolving || linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(14)
                .background(Color.jazbCard)

                if let errorKey {
                    Text(language.t(errorKey))
                        .font(AppFont.body(14))
                        .foregroundColor(errorKey == "nothing_downloadable" ? .jazbGold : .jazbSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 28)
                    Spacer()
                } else if candidates.isEmpty {
                    Spacer()
                    JazbMark(size: 44)
                    Spacer()
                } else {
                    List {
                        Section(language.t("candidates_found")) {
                            ForEach(candidates) { candidate in
                                CandidateRow(candidate: candidate) {
                                    selected = candidate
                                    showFormatChoice = true
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color.jazbBackground)
            .navigationTitle(language.t("tab_new"))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(language.t("choose_format"), isPresented: $showFormatChoice, titleVisibility: .visible) {
                Button(language.t("format_video")) { startSelected(.video) }
                Button(language.t("format_audio")) { startSelected(.audioOnly) }
                Button(language.t("cancel"), role: .cancel) {}
            }
        }
    }

    private func resolve() async {
        let trimmed = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidateURL = URL(string: trimmed)
        if candidateURL?.scheme == nil { candidateURL = URL(string: "https://" + trimmed) }
        guard let url = candidateURL, url.scheme?.hasPrefix("http") == true else {
            errorKey = "invalid_url"
            return
        }
        errorKey = nil
        candidates = []
        isResolving = true
        // YouTube hosts go to the native engine first; if it declines,
        // the webview resolver takes over, then the browser suggestion.
        if YouTubeEngine.isYouTube(url),
           let yt = await YouTubeEngine().resolve(url: url) {
            isResolving = false
            pageTitle = yt.title
            candidates = yt.candidates
            return
        }
        let page = await resolver.resolve(url)
        isResolving = false
        // The resolved content title (og:title / document title) — never
        // the bare host. Host only survives as the row subtitle.
        pageTitle = page.title
        if page.candidates.isEmpty {
            // Honest empty state: the resolver only ever returns real
            // media, so "nothing found" means exactly that.
            errorKey = "nothing_downloadable"
        } else {
            candidates = page.candidates
        }
    }

    private func startSelected(_ format: DownloadFormat) {
        guard let candidate = selected else { return }
        downloads.start(candidate: candidate,
                        title: pageTitle.isEmpty ? candidate.url.lastPathComponent : pageTitle,
                        format: format)
        selected = nil
    }
}
