import SwiftUI

/// About — the family's standard screen: identity, the version pill (read
/// from the bundle's marketing version, never hard-coded), the developer
/// credit, and exactly one GitHub link.
struct AboutView: View {
    @EnvironmentObject var language: LanguageManager

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                JazbMark(size: 96)
                    .padding(.top, 28)

                Text("جَذب Jazb")
                    .font(AppFont.title(26))
                    .foregroundColor(.white)

                Text(language.t("app_tagline"))
                    .font(AppFont.body())
                    .foregroundColor(.jazbSecondary)
                    .multilineTextAlignment(.center)

                Text("\(language.t("version")) \(appVersion)")
                    .font(AppFont.font(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .overlay(Capsule().stroke(Color.jazbStroke, lineWidth: 1))
                    .foregroundColor(.jazbSecondary)

                Text(language.t("about_desc"))
                    .font(AppFont.body(14))
                    .foregroundColor(.jazbSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)

                Divider()
                    .background(Color.jazbStroke)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 8)

                VStack(spacing: 8) {
                    Text(language.t("developed_by"))
                        .font(AppFont.caption(13))
                        .foregroundColor(.jazbSecondary)
                    Text(language.t("developer_name"))
                        .font(AppFont.font(size: 17, weight: .bold))
                        .foregroundColor(.white)
                    Link(destination: URL(string: "https://github.com/BakrFayez/jazb")!) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.forward.square")
                            Text("github.com/BakrFayez/jazb")
                                .font(AppFont.font(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.jazbGold)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .overlay(Capsule().stroke(Color.jazbGold.opacity(0.6), lineWidth: 1))
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 24)
            }
            .frame(maxWidth: .infinity)
        }
        .background(Color.jazbBackground)
        .navigationTitle(language.t("tab_about"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
