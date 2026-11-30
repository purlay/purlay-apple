import SwiftUI

/// Where the system draws a floating control's background, named by what it is for and not by how it is drawn.
public enum SurfaceRole: Sendable {
    /// A bar or a group of controls floating over content: the navigation layer.
    case floatingControl
    /// A transient panel over content: a menu, a popover's body.
    case panel
    /// A sentence said over whatever is on screen, a bar's title and buttons included: it must read on anything.
    case notice
}

extension View {
    /// A floating surface. From iOS 26 the system's Liquid Glass; before, a system material in the same shape.
    ///
    /// The one place an OS version decides how a surface looks: features call this and never write `#available`.
    /// Glass belongs on the navigation layer, never on content, so there is no role for a row or a card.
    @ViewBuilder
    public func purlaySurface(_ role: SurfaceRole, in shape: some Shape = Capsule()) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(role.glass, in: shape)
        } else {
            background(role.fallbackMaterial, in: shape)
        }
    }

    /// An interactive floating control surface (pills, floating composer clusters, quick actions).
    /// From iOS 26 it uses interactive Liquid Glass; before, a system material in the same shape.
    @ViewBuilder
    public func purlayInteractiveSurface(_ role: SurfaceRole, in shape: some Shape = Capsule()) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(role.fallbackMaterial, in: shape)
        }
    }
}

/// Groups neighbouring floating glass controls into a single render pass so they blend and morph cleanly on iOS 26+.
public struct PurlayGlassGroup<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

extension SurfaceRole {
    /// A notice's glass carries most of the surface's colour, so what is under it (a title, a row) does not read through
    /// its sentence; the others are the system's regular glass.
    @available(iOS 26, macOS 26, *)
    fileprivate var glass: Glass {
        switch self {
        case .floatingControl, .panel: .regular
        case .notice: .regular.tint(Brand.surface000.opacity(0.94))
        }
    }

    fileprivate var fallbackMaterial: Material {
        switch self {
        case .floatingControl: .bar
        case .panel: .regularMaterial
        case .notice: .thickMaterial
        }
    }
}
