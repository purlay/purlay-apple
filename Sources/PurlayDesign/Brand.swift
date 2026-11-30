import PurlayTokens
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    /// A token as a colour that follows the system appearance: its `light` value in light mode and its `dark` value in dark.
    init(_ token: TokenColor) {
        #if canImport(UIKit)
        self.init(
            uiColor: UIColor { traits in
                UIColor(token.value(in: traits.userInterfaceStyle == .dark ? .dark : .light))
            })
        #else
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor(token.value(in: isDark ? .dark : .light))
            })
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    fileprivate convenience init(_ rgba: RGBA) {
        self.init(red: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
    }
}
#else
extension NSColor {
    fileprivate convenience init(_ rgba: RGBA) {
        self.init(srgbRed: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
    }
}
#endif

/// The colours the app's own marks and screens are drawn in, from the shared tokens, so a change on the server reaches
/// the app with the next `scripts/generate` and nowhere else.
public enum Brand {
    // MARK: Surfaces
    public static let surface000 = Color(Colors.surface000)
    public static let surface050 = Color(Colors.surface050)
    public static let surface100 = Color(Colors.surface100)
    public static let surface200 = Color(Colors.surface200)
    public static let codeBg = Color(Colors.codeBg)
    public static let navSurface = Color(Colors.navSurface)
    public static let navSelected = Color(Colors.navSelected)

    // MARK: Borders
    public static let borderSubtle = Color(Colors.borderSubtle)
    public static let borderDefault = Color(Colors.borderDefault)
    public static let borderStrong = Color(Colors.borderStrong)
    public static let composerRest = Color(Colors.composerRest)
    public static let composerFocus = Color(Colors.composerFocus)

    // MARK: Inks & Accent
    /// The one accent fill: a primary button, the tint. Never text; text on it is `onAccent`.
    public static let accent = Color(Colors.accent)
    public static let onAccent = Color(Colors.onAccent)
    /// The accent as text and icons: a link, a glyph on glass. It keeps its contrast where `accent`, a fill, would not.
    public static let accentText = Color(Colors.accentText)
    public static let accentSubtle = Color(Colors.accentSubtle)
    public static let ink = Color(Colors.ink)
    public static let inkMuted = Color(Colors.inkMuted)
    public static let inkSubtle = Color(Colors.inkSubtle)
    public static let match = Color(Colors.match)

    // MARK: Status
    public static let danger = Color(Colors.danger)
    public static let warning = Color(Colors.warning)
    public static let success = Color(Colors.success)
    public static let onStatus = Color(Colors.onStatus)
    public static let dangerText = Color(Colors.dangerText)
    public static let warningText = Color(Colors.warningText)
    public static let successText = Color(Colors.successText)
    public static let dangerSubtle = Color(Colors.dangerSubtle)
    public static let warningSubtle = Color(Colors.warningSubtle)
    public static let successSubtle = Color(Colors.successSubtle)

    // MARK: Syntax
    public static let syntaxKeyword = Color(Colors.syntaxKeyword)
    public static let syntaxString = Color(Colors.syntaxString)
    public static let syntaxNumber = Color(Colors.syntaxNumber)
    public static let syntaxComment = Color(Colors.syntaxComment)
    public static let syntaxFunction = Color(Colors.syntaxFunction)
    public static let syntaxType = Color(Colors.syntaxType)
    public static let syntaxOperator = Color(Colors.syntaxOperator)

    // MARK: Avatars & Accessibility Helpers
    private static let avatarPalette: [Color] = [
        Color(Colors.avatar1),
        Color(Colors.avatar2),
        Color(Colors.avatar3),
        Color(Colors.avatar4),
        Color(Colors.avatar5),
        Color(Colors.avatar6),
    ]

    /// Deterministic avatar fill chosen from the shared palette so each person keeps one tone across devices.
    public static func avatar(for seed: String) -> Color {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash &<< 5) &+ hash) ^ UInt64(byte)
        }
        return avatarPalette[Int(hash % UInt64(avatarPalette.count))]
    }

    public static func quietInk(_ contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? ink : inkMuted
    }

    public static func subtleInk(_ contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? ink : inkSubtle
    }

    public static func hairline(_ contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? borderStrong : borderSubtle
    }

    /// Flat deep-crimson fill for high-urgency badges and incident banners paired with crisp white (`onAccent`) ink (>= 6.47:1 AA).
    public static let dangerFill = Color(
        TokenColor(
            name: "danger-fill",
            light: Colors.dangerText.light,
            dark: Colors.dangerText.light,
            midnight: Colors.dangerText.light
        ))
}
