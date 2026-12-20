import SwiftUI
import UserNotifications

/// Settings: language (Arabic default / English, with real RTL/LTR
/// switching), the completion-notifications toggle, and the About screen.
struct SettingsView: View {
    @EnvironmentObject var language: LanguageManager
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        NavigationStack {
            List {
                Section(language.t("language")) {
                    Picker(language.t("language"), selection: $language.lang) {
                        Text(language.t("arabic")).tag(Lang.ar)
                        Text(language.t("english")).tag(Lang.en)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.jazbCard)
                }

                Section {
                    Toggle(language.t("notifications"), isOn: $settings.notificationsEnabled)
                        .font(AppFont.body())
                        .tint(.jazbGold)
                        .listRowBackground(Color.jazbCard)
                        .onChange(of: settings.notificationsEnabled) { enabled in
                            // Ask in context: the moment the user turns it on.
                            if enabled { DownloadManager.requestNotificationAuthorization() }
                        }
                }

                Section {
                    Text(language.t("files_note"))
                        .font(AppFont.caption(13))
                        .foregroundColor(.jazbSecondary)
                        .listRowBackground(Color.jazbCard)
                }

                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        HStack(spacing: 10) {
                            JazbMark(size: 30)
                            Text(language.t("about_row"))
                                .font(AppFont.body())
                                .foregroundColor(.white)
                        }
                    }
                    .listRowBackground(Color.jazbCard)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.jazbBackground)
            .navigationTitle(language.t("tab_settings"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
