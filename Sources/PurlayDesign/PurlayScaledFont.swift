import PurlayTokens
import SwiftUI

extension TypeStyle {
    /// The token's weight as SwiftUI names it.
    public var fontWeight: Font.Weight {
        switch weight {
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        default: .bold
        }
    }
}

extension View {
    /// Sets a token's size as the font, grown with Dynamic Type on iOS and iPadOS (relative to the nearest system text
    /// style) and kept at the token's size on the Mac, which has no Dynamic Type. `weight` and `design` override the
    /// token's own.
    public func purlayFont(
        _ style: TypeStyle,
        weight: Font.Weight? = nil,
        design: Font.Design? = nil
    ) -> some View {
        modifier(
            PurlayScaledFont(
                size: style.size,
                weight: weight ?? style.fontWeight,
                design: design ?? (style.family == .mono ? .monospaced : .default)
            )
        )
    }

    /// Sets a point size as the font, grown with Dynamic Type on iOS and iPadOS and fixed on the Mac. For the few
    /// sizes the tokens derive (a glyph two points under `fine`).
    public func purlayFont(
        size: Double,
        weight: Font.Weight = .regular,
        design: Font.Design = .default
    ) -> some View {
        modifier(PurlayScaledFont(size: size, weight: weight, design: design))
    }
}

/// A fixed token size that scales with the person's text size on iOS and iPadOS, through `@ScaledMetric` so a
/// `dynamicTypeSize` set in the environment (a preview, a capped screen) is honoured too.
struct PurlayScaledFont: ViewModifier {
    let weight: Font.Weight
    let design: Font.Design
    #if os(iOS)
    @ScaledMetric private var scaledSize: Double
    #else
    private let scaledSize: Double
    #endif

    init(size: Double, weight: Font.Weight, design: Font.Design) {
        self.weight = weight
        self.design = design
        #if os(iOS)
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: Self.textStyle(forSize: size))
        #else
        scaledSize = size
        #endif
    }

    func body(content: Content) -> some View {
        content.font(.system(size: scaledSize, weight: weight, design: design))
    }

    /// The system text style whose default size is nearest above a token's, so the token grows at that style's rate.
    static func textStyle(forSize size: Double) -> Font.TextStyle {
        switch size {
        case ..<11.5: .caption2
        case ..<12.5: .caption
        case ..<14: .footnote
        case ..<15.5: .subheadline
        case ..<16.5: .callout
        case ..<19: .body
        case ..<21: .title3
        case ..<26: .title2
        default: .title
        }
    }
}
