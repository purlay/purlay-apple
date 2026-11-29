import SwiftUI

/// How much a button matters on its screen.
public enum ButtonRank: Sendable {
    case primary
    case secondary
}

extension View {
    /// A button of the given rank. From iOS 26 the system's prominent or regular glass; before, bordered prominent or bordered.
    @ViewBuilder
    public func purlayButton(_ rank: ButtonRank) -> some View {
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
            scrollEdgeEffectStyle(.hard, for: [.top, .bottom])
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

    /// How a notice arrives and leaves: from iOS 26 it materializes as glass; before, it slides in from the top.
    @ViewBuilder
    public func purlayNoticeTransition() -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffectTransition(.materialize)
        } else {
            transition(.move(edge: .top).combined(with: .opacity))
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

extension ToolbarContent {
    /// Removes the shared glass background pill behind a custom avatar button on iOS 26 and tightens margins on iOS 27+.
    @ToolbarContentBuilder
    public func purlayToolbarAvatarChrome() -> some ToolbarContent {
        if #available(iOS 27, macOS 27, *) {
            sharedBackgroundVisibility(.hidden)
                .contentMarginsRemoved()
        } else if #available(iOS 26, macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

extension View {
    /// A fixed filter header above scrolled lists with breathable spacing and iOS 26+ glass edge transition.
    @ViewBuilder
    public func purlayTopFilterBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, macOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0) { bar() }
        } else {
            safeAreaInset(edge: .top, spacing: 0) {
                bar().background(Brand.surface000)
            }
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
