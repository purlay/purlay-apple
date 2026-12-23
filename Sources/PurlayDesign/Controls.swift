import PurlayTokens
import SwiftUI

/// Visual variant for interactive Purlay buttons with consistent Apple HIG proportions and pointer hover feedback.
public enum PurlayButtonVariant: Sendable {
    case primary
    case secondary
    case ghost
    case destructive
}

/// Container shape for `purlayActionButton`.
public enum PurlayButtonShape: Sendable {
    case rounded
    case capsule
    case circle
}

/// How much a button matters on its screen.
public enum ButtonRank: Sendable {
    case primary
    case secondary
}

extension View {
    /// Applies a Purlay HIG button style with pointer hover feedback, crisp borders, and responsive spring scale.
    public func purlayActionButton(
        _ variant: PurlayButtonVariant,
        compact: Bool = false,
        shape: PurlayButtonShape = .rounded
    ) -> some View {
        buttonStyle(PurlayActionButtonStyle(variant: variant, compact: compact, shape: shape))
    }

    /// A button of the given rank. On macOS uses hover-aware Purlay chrome; on iOS 26 uses Liquid Glass.
    @ViewBuilder
    public func purlayButton(_ rank: ButtonRank) -> some View {
        #if os(macOS)
        purlayActionButton(rank == .primary ? .primary : .secondary, compact: false, shape: .capsule)
        #else
        switch rank {
        case .primary:
            if #available(iOS 26, macOS 26, *) {
                buttonStyle(.glassProminent).controlSize(.large).tint(Brand.accent)
            } else {
                buttonStyle(.borderedProminent).controlSize(.large).tint(Brand.accent)
            }
        case .secondary:
            if #available(iOS 26, macOS 26, *) {
                buttonStyle(.glass).controlSize(.large)
            } else {
                buttonStyle(.bordered).controlSize(.large)
            }
        }
        #endif
    }

    /// Adaptive tab shell: the tabs in the bar on top on iPad (the person can open them as a sidebar), the system's floating
    /// tab bar on iPhone. The bar is not minimized on scroll: minimized, it hid three of the five tabs and stayed so at the top
    /// of a list.
    public func purlayAdaptiveTabShell() -> some View {
        #if os(iOS)
        // On iPad the tabs start in the bar on top: Chat already shows its list beside the channel, and a sidebar of five
        // tabs beside both takes the room the conversation needs. The person can still open the sidebar.
        tabViewStyle(.sidebarAdaptable)
            .defaultAdaptableTabBarPlacement(.tabBar)
        #else
        tabViewStyle(.sidebarAdaptable)
        #endif
    }

    /// An iPad's shell: the system's sidebar, open by default, which the person can collapse to the bar on top. Its glass,
    /// its sections and their arrangement are the system's own.
    public func purlaySidebarTabShell() -> some View {
        #if os(iOS)
        tabViewStyle(.sidebarAdaptable)
            .defaultAdaptableTabBarPlacement(.sidebar)
        #else
        tabViewStyle(.sidebarAdaptable)
        #endif
    }

    /// Gently softens inactive multi-window chrome on iPadOS / macOS while keeping content legible.
    public func purlayDimWhenInactive() -> some View {
        modifier(DimWhenInactiveModifier())
    }

    /// A text field with the system's rounded border. From the 27 releases the bordered style with a rounded-rectangle border,
    /// which replaces `.roundedBorder`; before, `.roundedBorder`.
    public func purlayTextField() -> some View {
        modifier(PurlayTextFieldModifier())
    }

    /// A list that scrolls under a bar holding a search field and over the tab bar: from iOS 26 both edges are firm, so
    /// rows passing under them are not read through the field or the tabs.
    @ViewBuilder
    public func purlayFirmEdges() -> some View {
        if #available(iOS 26, macOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        } else {
            self
        }
    }

    /// A bar pinned to the bottom edge, over content that scrolls beneath it. From iOS 26 the system's scroll edge effect
    /// softens the content under it; before, the bar sits on a material.
    @ViewBuilder
    public func purlayBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, macOS 26, *) {
            safeAreaBar(edge: .bottom) { bar() }
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            safeAreaInset(edge: .bottom) { bar().background(.bar) }
        }
    }

    /// How a notice arrives and leaves: from iOS 26 it materializes as glass; before, it slides in when motion allows.
    public func purlayNoticeTransition() -> some View {
        modifier(PurlayNoticeTransitionModifier())
    }
}

private struct PurlayNoticeTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffectTransition(reduceMotion ? .identity : .materialize)
        } else if reduceMotion {
            content.transition(.opacity)
        } else {
            content.transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Where notices stack. From iOS 26 they share one glass container, so glass notices blend and morph together.
public struct PurlayNoticeStack<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer { stack }
        } else {
            stack
        }
    }

    private var stack: some View {
        VStack(spacing: 8) { content }
    }
}

/// The button that closes a sheet without doing anything else, for a toolbar's cancellation place. From iOS 26 the system's close
/// button (an xmark, `role: .close`); before, the label as a plain toolbar button. Either way VoiceOver reads the label.
public struct PurlayCloseButton: View {
    private let label: Text
    private let action: () -> Void

    public init(_ label: Text, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        if #available(iOS 26, macOS 26, *) {
            Button(role: .close, action: action).accessibilityLabel(label)
        } else {
            Button(action: action) { label }
        }
    }
}

private struct PurlayTextFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27, macOS 27, *) {
            content.textFieldStyle(.bordered).textInputBorderShape(.roundedRectangle)
        } else {
            content.textFieldStyle(.roundedBorder)
        }
    }
}

private struct DimWhenInactiveModifier: ViewModifier {
    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        content.opacity(appearsActive ? 1.0 : 0.65)
    }
}

extension View {
    /// Adds the bar item that is a person's avatar, without the shared glass pill behind it on iOS 26 and with the bar's
    /// margins tightened on iOS 27 and later.
    ///
    /// The OS version is asked about here, on the view, and never inside a `ToolbarContentBuilder`: an `#available` there needs
    /// a SwiftUI symbol the iOS 27.2 SDK does not export, and an optimised build then fails to link.
    @ViewBuilder
    public func purlayAvatarToolbar(@ToolbarContentBuilder _ avatar: () -> some ToolbarContent) -> some View {
        if #available(iOS 27, macOS 27, *) {
            toolbar { avatar().sharedBackgroundVisibility(.hidden).contentMarginsRemoved() }
        } else if #available(iOS 26, macOS 26, *) {
            toolbar { avatar().sharedBackgroundVisibility(.hidden) }
        } else {
            toolbar(content: avatar)
        }
    }
}

extension View {
    /// A fixed filter header above scrolled lists, on the system's translucent bar material with a hairline under it, so
    /// rows scrolled beneath it read as beneath it rather than mixing with its controls; the iOS 26+ glass edge transition
    /// softens the seam.
    @ViewBuilder
    public func purlayTopFilterBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, macOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0) { bar().modifier(PurlayTopFilterBarBackground()) }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            safeAreaInset(edge: .top, spacing: 0) {
                bar().modifier(PurlayTopFilterBarBackground())
            }
        }
    }

    /// Interactive send button chrome: tinted Liquid Glass on iOS 26+, solid accent before; subdued surface when inactive.
    @ViewBuilder
    public func purlayComposerSendChrome(active: Bool) -> some View {
        if active {
            if #available(iOS 26, macOS 26, *) {
                glassEffect(.regular.tint(Brand.accent).interactive(), in: Circle())
            } else {
                background(Brand.accent, in: Circle())
            }
        } else {
            purlaySurface(.floatingControl, in: Circle())
        }
    }

    /// A floating round button, or a menu that opens from one, in the accent: the system's own prominent glass from
    /// iOS 26, so a menu grows out of the circle and returns to it in the system's motion; a filled circle before.
    @ViewBuilder
    public func purlayFloatingAction() -> some View {
        if #available(iOS 26, macOS 26, *) {
            buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(Brand.accent)
        } else {
            buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(Brand.accent)
        }
    }
}

private struct PurlayTopFilterBarBackground: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(.bar)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Brand.hairline(contrast))
                    .frame(height: Stroke.strokeHairline)
            }
    }
}

private struct PurlayActionButtonStyle: ButtonStyle {
    let variant: PurlayButtonVariant
    let compact: Bool
    let shape: PurlayButtonShape

    func makeBody(configuration: Configuration) -> some View {
        PurlayActionButtonBody(
            configuration: configuration,
            variant: variant,
            compact: compact,
            shape: shape
        )
    }
}

private struct PurlayActionButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let variant: PurlayButtonVariant
    let compact: Bool
    let shape: PurlayButtonShape

    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var minHeight: Double {
        #if os(macOS)
        compact ? 32 : 36
        #else
        Size.sizeControlTouch
        #endif
    }

    private var horizontalPadding: Double {
        if shape == .circle { return 0 }
        if compact {
            return shape == .capsule ? Spacing.space3_5 : Spacing.space3
        }
        return shape == .capsule ? Spacing.space4 + 2 : Spacing.space4
    }

    private var cornerRadius: Double {
        compact ? Radius.radiusControl : Radius.radiusPrimary
    }

    private var labelFont: Font {
        #if os(macOS)
        compact ? .system(size: Typography.control.size, weight: .medium) : .system(size: 13.5, weight: .semibold)
        #else
        compact ? .subheadline.weight(.medium) : .subheadline.weight(.semibold)
        #endif
    }

    private var foreground: Color {
        if !isEnabled { return Brand.disabledInk }
        switch variant {
        case .primary:
            return Brand.onAccent
        case .secondary:
            return Brand.ink
        case .ghost:
            return hovered || configuration.isPressed ? Brand.ink : Brand.inkMuted
        case .destructive:
            return hovered || configuration.isPressed ? Brand.onAccent : Brand.dangerText
        }
    }

    private var backgroundFill: Color {
        if !isEnabled {
            return variant == .ghost ? .clear : Brand.disabledBg
        }
        switch variant {
        case .primary:
            if configuration.isPressed { return Brand.primaryPress }
            return hovered ? Brand.primaryHover : Brand.primary
        case .secondary:
            if configuration.isPressed { return Brand.buttonPress }
            return hovered ? Brand.buttonHover : Brand.workSurface
        case .ghost:
            if configuration.isPressed { return Brand.buttonPress }
            return hovered ? Brand.tintHover : .clear
        case .destructive:
            if configuration.isPressed { return Brand.dangerFillHover }
            return hovered ? Brand.dangerFill : Brand.dangerSubtle
        }
    }

    private var borderStroke: Color {
        if !isEnabled {
            return variant == .secondary ? Brand.borderSubtle : .clear
        }
        switch variant {
        case .primary:
            return contrast == .increased ? Brand.focusOnFill : .clear
        case .secondary:
            if contrast == .increased { return Brand.borderStrong }
            return hovered ? Brand.buttonEdgeHover : Brand.buttonEdge
        case .ghost:
            return .clear
        case .destructive:
            if contrast == .increased { return Brand.dangerFillHover }
            return hovered || configuration.isPressed ? Brand.dangerFillHover : Brand.pillRedEdge
        }
    }

    var body: some View {
        let content = configuration.label
            .font(labelFont)
            .foregroundStyle(foreground)
            .padding(.horizontal, horizontalPadding)
            .frame(minWidth: shape == .circle ? minHeight : nil, minHeight: minHeight)
            .contentShape(pillShape)

        content
            .background(backgroundFill, in: pillShape)
            .overlay {
                borderOverlay
                    .allowsHitTesting(false)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .onHover { hovering in
                hovered = hovering
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovered)
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }

    private var pillShape: AnyShape {
        switch shape {
        case .rounded: AnyShape(RoundedRectangle(cornerRadius: cornerRadius))
        case .capsule: AnyShape(Capsule())
        case .circle: AnyShape(Circle())
        }
    }

    @ViewBuilder
    private var borderOverlay: some View {
        switch shape {
        case .rounded:
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(borderStroke, lineWidth: Stroke.strokeHairline)
        case .capsule:
            Capsule()
                .strokeBorder(borderStroke, lineWidth: Stroke.strokeHairline)
        case .circle:
            Circle()
                .strokeBorder(borderStroke, lineWidth: Stroke.strokeHairline)
        }
    }
}
