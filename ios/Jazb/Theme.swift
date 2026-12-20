import SwiftUI
import UIKit
import CoreText

/// Jazb identity — identical across every version:
/// warm dark background #101010, gold #E3A82B, Cairo typeface when bundled.
extension Color {
    static let jazbBackground = Color(red: 0x10 / 255, green: 0x10 / 255, blue: 0x10 / 255)
    static let jazbGold = Color(red: 0xE3 / 255, green: 0xA8 / 255, blue: 0x2B / 255)
    static let jazbCard = Color(red: 0x1C / 255, green: 0x1A / 255, blue: 0x17 / 255)
    static let jazbStroke = Color(red: 0x33 / 255, green: 0x2F / 255, blue: 0x28 / 255)
    static let jazbSecondary = Color(red: 0.62, green: 0.60, blue: 0.56)
}

/// Registers any Cairo TTF/OTF files the CI build dropped into the app bundle.
/// Fully defensive: when no font files are present the app silently falls back
/// to the system font (see AppFont). This is why Info.plist carries no
/// UIAppFonts entries — registration is conditional on the files existing.
enum FontRegistrar {
    static func registerBundledFonts() {
        for ext in ["ttf", "otf"] {
            for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [] {
                var error: Unmanaged<CFError>?
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            }
        }
    }
}

/// Font helper: bundled "Cairo" when available, system font otherwise.
enum AppFont {
    private static func cairoName(for weight: Font.Weight) -> String? {
        let candidates: [String]
        switch weight {
        case .bold, .semibold, .heavy, .black:
            candidates = ["Cairo-Bold", "Cairo-SemiBold", "Cairo"]
        default:
            candidates = ["Cairo-Regular", "Cairo"]
        }
        return candidates.first { UIFont(name: $0, size: 12) != nil }
    }

    static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let name = cairoName(for: weight) { return .custom(name, size: size) }
        return .system(size: size, weight: weight)
    }

    static func title(_ size: CGFloat = 20) -> Font { font(size: size, weight: .bold) }
    static func body(_ size: CGFloat = 15) -> Font { font(size: size) }
    static func caption(_ size: CGFloat = 12) -> Font { font(size: size) }
}

/// The app mark: molten-gold download arrow on warm black, drawn in SwiftUI
/// so it is identical on every screen that needs it.
struct JazbMark: View {
    var size: CGFloat = 84
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(Color.jazbBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .stroke(Color.jazbGold.opacity(0.55), lineWidth: 1.5)
                )
            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.46, weight: .black))
                .foregroundColor(.jazbGold)
        }
        .frame(width: size, height: size)
    }
}
