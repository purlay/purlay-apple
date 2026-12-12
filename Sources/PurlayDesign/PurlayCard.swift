import PurlayTokens
import SwiftUI

extension View {
    /// Applies a `TokenShadow` (including multi-layer v6 shadows) matching the current color scheme, tuned for clear UI elevation.
    public func purlayTokenShadow(_ shadow: TokenShadow, intensity: Double = 0.42) -> some View {
        modifier(PurlayTokenShadowModifier(shadow: shadow, intensity: intensity))
    }

    /// Elevated or resting tonal card container aligned to `tokens.json` v6 borders, surfaces and shadows.
    public func purlayCard(elevated: Bool = false, cornerRadius: Double = Radius.radius3) -> some View {
        modifier(PurlayCardModifier(elevated: elevated, cornerRadius: cornerRadius))
    }

    /// Controls system bar visibility without invoking soft-deprecated `.toolbar(_:for:)` outside `PurlayDesign`.
    @ViewBuilder
    public func purlayToolbarVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        switch bars.count {
        case 1:
            if #available(iOS 18, macOS 15, *) {
                toolbarVisibility(visibility, for: bars[0])
            } else {
                self
            }
        case 2:
            if #available(iOS 18, macOS 15, *) {
                toolbarVisibility(visibility, for: bars[0], bars[1])
            } else {
                self
            }
        default:
            self
        }
    }

    /// Blends the macOS window toolbar seamlessly into the tonal page background under it.
    @ViewBuilder
    public func purlayWindowToolbarSeamless() -> some View {
        #if os(macOS)
        if #available(macOS 15, *) {
            toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Applies `TypeStyle` typography from `PurlayTokens` across iOS, iPadOS and macOS.
    public func purlayType(_ style: TypeStyle) -> some View {
        let weight: Font.Weight =
            switch style.weight {
            case ..<350: .light
            case ..<450: .regular
            case ..<550: .medium
            case ..<650: .semibold
            default: .bold
            }
        let design: Font.Design = style.family == .mono ? .monospaced : .default
        let extraSpacing = max(0, style.lineHeight - style.size * 1.25)
        return font(.system(size: style.size, weight: weight, design: design))
            .tracking(style.kerning)
            .lineSpacing(extraSpacing)
    }
}

private struct PurlayTokenShadowModifier: ViewModifier {
    let shadow: TokenShadow
    let intensity: Double
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let appearance: Appearance = colorScheme == .dark ? .dark : .light
        let layers = shadow.layers(in: appearance).filter { !$0.inset }
        content
            .modifier(SingleShadowLayer(layer: layers.indices.contains(0) ? layers[0] : nil, intensity: intensity))
            .modifier(
                SingleShadowLayer(layer: layers.indices.contains(1) ? layers[1] : nil, intensity: intensity * 0.7)
            )
            .modifier(
                SingleShadowLayer(layer: layers.indices.contains(2) ? layers[2] : nil, intensity: intensity * 0.5)
            )
    }
}

private struct SingleShadowLayer: ViewModifier {
    let layer: ShadowValue?
    let intensity: Double

    @ViewBuilder
    func body(content: Content) -> some View {
        if let layer {
            let scaled = RGBA(
                layer.colour.red,
                layer.colour.green,
                layer.colour.blue,
                min(1, max(0, layer.colour.alpha * intensity))
            )
            content.shadow(
                color: Color(scaled),
                radius: max(1, layer.blur * 0.35),
                x: layer.x * 0.65,
                y: layer.y * 0.65
            )
        } else {
            content
        }
    }
}

private struct PurlayCardModifier: ViewModifier {
    let elevated: Bool
    let cornerRadius: Double
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(
                Brand.workSurface,
                in: .rect(cornerRadius: cornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                        lineWidth: Stroke.strokeHairline
                    )
                    .allowsHitTesting(false)
            }
            .purlayTokenShadow(
                elevated ? Shadows.shadowRaised : Shadows.shadowCard,
                intensity: elevated ? 0.85 : 0.45
            )
    }
}
