import SwiftUI
import UIKit

/// Receives background-URL-session events so downloads that finish while the
/// app is suspended still complete cleanly.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        DownloadManager.shared.backgroundCompletionHandler = completionHandler
    }
}

@main
struct JazbApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var language = LanguageManager()
    @StateObject private var settings = SettingsStore()
    @StateObject private var history = HistoryStore()
    private let downloads = DownloadManager.shared

    init() {
        FontRegistrar.registerBundledFonts()
        DownloadManager.shared.historyStore = history
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(language)
                .environmentObject(settings)
                .environmentObject(history)
                .environmentObject(downloads)
                .environment(\.layoutDirection, language.lang.isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: language.lang.rawValue))
                .preferredColorScheme(.dark)
                .tint(.jazbGold)
        }
    }
}
