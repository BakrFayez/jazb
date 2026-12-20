import SwiftUI

/// The family flow, in iPhone form: New Download · Queue · History ·
/// Built-in Browser · Settings (About lives inside Settings, as a screen).
struct ContentView: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var history: HistoryStore

    var body: some View {
        TabView {
            NewDownloadView()
                .tabItem { Label(language.t("tab_new"), systemImage: "arrow.down.circle") }

            QueueView()
                .tabItem { Label(language.t("tab_queue"), systemImage: "tray.and.arrow.down") }
                .badge(downloads.active.count)

            HistoryView()
                .tabItem { Label(language.t("tab_history"), systemImage: "clock") }

            BrowserScreen()
                .tabItem { Label(language.t("tab_browser"), systemImage: "safari") }

            SettingsView()
                .tabItem { Label(language.t("tab_settings"), systemImage: "gearshape") }
        }
        .background(Color.jazbBackground)
        .onAppear { downloads.historyStore = history }
    }
}
