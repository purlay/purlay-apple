#if os(macOS)
import AppKit
import PurlayDesign
import PurlayTokens
import SwiftUI

/// Local presentation preferences, shared by every window and the Settings scene.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var native: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// A transient control surface, with an opaque, outlined equivalent for accessibility settings.
/// The one switch for Liquid Glass on what the app draws itself (its floating controls, lists and buttons). The system's own bars keep
/// the system's glass, which only the system's accessibility settings change.
enum LiquidGlass {
    static let key = "appearance.liquidGlass"
}

struct ControlSurface: ViewModifier {
    var radius: Double = Radius.radiusOverlay
    var interactive = false
    var borderColor: Color?
    var borderWidth: Double?
    @AppStorage(LiquidGlass.key) private var liquidGlass = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let resolvedBorder = borderColor ?? (contrast == .increased ? Brand.borderStrong : Brand.borderSubtle)
        let resolvedWidth = borderWidth ?? (contrast == .increased ? Stroke.strokeFocus : Stroke.strokeHairline)
        if !liquidGlass || reduceTransparency || contrast == .increased {
            content
                .background(Brand.workSurface, in: .rect(cornerRadius: radius))
                .overlay {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(resolvedBorder, lineWidth: resolvedWidth)
                        .allowsHitTesting(false)
                }
                .purlayTokenShadow(Shadows.shadowCard, intensity: 0.35)
        } else {
            content
                .background(Brand.workSurface.opacity(0.94), in: .rect(cornerRadius: radius))
                .glassEffect(interactive ? .regular.interactive() : .regular, in: .rect(cornerRadius: radius))
                .overlay {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(resolvedBorder, lineWidth: resolvedWidth)
                        .allowsHitTesting(false)
                }
        }
    }
}

/// Purlay's cool-blue tinted sidebar surface (`navSurface`) with subtle macOS translucency, unified across Chat and Projects.
struct SidebarSurface: ViewModifier {
    @AppStorage("sidebar.translucent") private var translucent = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var opaque: Bool { !translucent || reduceTransparency }

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background {
                if opaque {
                    Brand.navSurface.ignoresSafeArea()
                } else {
                    ZStack {
                        Rectangle().fill(.regularMaterial)
                        Brand.navSurface.opacity(0.84)
                    }
                    .ignoresSafeArea()
                }
            }
    }
}
#endif
