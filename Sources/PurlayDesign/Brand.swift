import PurlayTokens
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    /// Converts a resolved `RGBA` token value into a SwiftUI `Color`.
    public init(_ rgba: RGBA) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor(rgba))
        #else
        self.init(nsColor: NSColor(rgba))
        #endif
    }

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
    public static let surfaceWell = Color(Colors.surfaceWell)
    public static let surfaceRaised2 = Color(Colors.surfaceRaised2)
    public static let codeBg = Color(Colors.codeBg)
    public static let navRail = Color(Colors.navRail)
    public static let navSurface = Color(Colors.navSurface)
    public static let navHover = Color(Colors.navHover)
    public static let navSelected = Color(Colors.navSelected)
    public static let navBorder = Color(Colors.navBorder)
    public static let workPage = Color(Colors.tablePage)
    public static let workSurface = Color(Colors.tableSurface)
    public static let workHead = Color(Colors.tableHead)
    public static let workHover = Color(Colors.tableHover)
    public static let workSelected = Color(Colors.tableSelected)
    public static let workBorder = Color(Colors.tableBorder)
    public static let workDivider = Color(Colors.tableDivider)
    /// The neutral count badge of a Projects place (My work, No project) and a sidebar page (D-400, D-438).
    public static let workNavCount = Color(Colors.workNavCount)
    /// A Board column's well: a grey a tone off the white page in light, a step below it in the dark themes (D-418, D-421).
    public static let boardWell = Color(Colors.boardWell)
    public static let timelineToday = Color(Colors.timelineToday)
    public static let timelineTodayInk = Color(Colors.timelineTodayInk)
    public static let timelineWeekend = Color(Colors.timelineWeekend)
    public static let timelineHatch = Color(Colors.timelineHatch)
    public static let timelineSummary = Color(Colors.timelineSummary)
    public static let timelineConflict = Color(Colors.timelineConflict)
    public static let progressTrack = Color(Colors.progressTrack)

    // MARK: Borders
    public static let borderSubtle = Color(Colors.borderSubtle)
    public static let borderDefault = Color(Colors.borderDefault)
    public static let borderStrong = Color(Colors.borderStrong)
    public static let edgeContainer = Color(Colors.edgeContainer)
    /// A secondary button's resting edge: soft, never a dark frame (D-400).
    public static let buttonEdge = Color(Colors.buttonEdge)
    public static let buttonEdgeHover = Color(Colors.buttonEdgeHover)
    /// A text field's, a search's and a field-like picker's edge, in every product (D-400).
    public static let fieldEdge = Color(Colors.fieldEdge)
    public static let fieldEdgeHover = Color(Colors.fieldEdgeHover)
    public static let fieldEdgeBottom = Color(Colors.fieldEdgeBottom)
    public static let composerRest = Color(Colors.composerRest)
    public static let composerFocus = Color(Colors.composerFocus)

    // MARK: Inks, Inputs & Accent
    /// The one accent fill: a primary button, the tint. Never text; text on it is `onAccent`.
    public static let accent = Color(Colors.accent)
    public static let accentHover = Color(Colors.accentHover)
    public static let onAccent = Color(Colors.onAccent)
    public static let primary = Color(Colors.primary)
    public static let primaryHover = Color(Colors.primaryHover)
    public static let primaryPress = Color(Colors.primaryPress)
    public static let buttonHover = Color(Colors.buttonHover)
    public static let buttonPress = Color(Colors.buttonPress)
    public static let tintHover = Color(Colors.tintHover)
    public static let disabledBg = Color(Colors.disabledBg)
    public static let disabledInk = Color(Colors.disabledInk)
    public static let focusRing = Color(Colors.focusRing)
    public static let focusOnFill = Color(Colors.focusOnFill)
    public static let field = Color(Colors.field)
    public static let scrim = Color(Colors.scrim)
    public static let skeleton = Color(Colors.skeleton)
    /// The accent as text and icons: a link, a glyph on glass. It keeps its contrast where `accent`, a fill, would not.
    public static let accentText = Color(Colors.accentText)
    public static let accentSubtle = Color(Colors.accentSubtle)
    public static let accentSoft = Color(Colors.accentSoft)
    public static let ink = Color(Colors.ink)
    public static let inkMuted = Color(Colors.inkMuted)
    public static let inkSubtle = Color(Colors.inkSubtle)
    public static let inkSecondary = Color(Colors.inkSecondary)
    public static let inkTertiary = Color(Colors.inkTertiary)
    public static let match = Color(Colors.match)

    // MARK: Pills & Badges
    public static let pillNeutralBg = Color(Colors.pillNeutralBg)
    public static let pillNeutralInk = Color(Colors.pillNeutralInk)
    public static let pillNeutralEdge = Color(Colors.pillNeutralEdge)
    public static let pillRedEdge = Color(Colors.pillRedEdge)

    // MARK: Dashboard & Health Viz
    public static let dashOnTrack = Color(Colors.dashVizOn)
    public static let dashAtRisk = Color(Colors.dashVizRisk)
    public static let dashLate = Color(Colors.dashVizLate)
    public static let dashDone = Color(Colors.dashVizDone)
    public static let dashTrack = Color(Colors.dashVizTrack)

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
    public static let syntaxType = Color(Colors.syntaxFunction)
    public static let syntaxOperator = Color(Colors.syntaxOperator)

    // MARK: Avatars & Accessibility Helpers
    private static let avatarTokens: [TokenColor] = [
        Colors.avatar1,
        Colors.avatar2,
        Colors.avatar3,
        Colors.avatar4,
        Colors.avatar5,
        Colors.avatar6,
    ]

    private static let avatarPalette: [Color] = avatarTokens.map { Color($0) }

    /// Resolves a token explicitly against a SwiftUI `ColorScheme` (safe inside UIKit-hosted sidebar bars where traits can lag).
    public static func color(_ token: TokenColor, in scheme: ColorScheme) -> Color {
        Color(token.value(in: scheme == .dark ? .dark : .light))
    }

    private static func avatarIndex(for seed: String) -> Int {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash &<< 5) &+ hash) ^ UInt64(byte)
        }
        return Int(hash % UInt64(avatarTokens.count))
    }

    /// Deterministic avatar fill chosen from the shared palette so each person keeps one tone across devices.
    public static func avatar(for seed: String) -> Color {
        avatarPalette[avatarIndex(for: seed)]
    }

    /// Deterministic avatar fill resolved explicitly against a SwiftUI `ColorScheme`.
    public static func avatar(for seed: String, in scheme: ColorScheme) -> Color {
        color(avatarTokens[avatarIndex(for: seed)], in: scheme)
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

    /// Deep crimson fill for high-urgency badges and destructive hover/active states paired with `onAccent` ink.
    public static let dangerFill = Color(Colors.dangerFill)
    public static let dangerFillHover = Color(Colors.dangerFillHover)
}
