import PurlayTokens
import SwiftUI

/// An animated dropdown menu presented as a popover card with smooth scale + slide entrance, hover-highlighted rows,
/// and reduced-motion support across macOS, iOS, and iPadOS.
public struct PurlayDropdownMenu<Label: View, Content: View>: View {
    private let arrowEdge: Edge
    private let minWidth: CGFloat
    private let isDisabled: Bool
    private let inToolbar: Bool
    private let label: (Bool) -> Label
    private let content: (@escaping () -> Void) -> Content

    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// In a window's toolbar (`inToolbar`) the button keeps the system's own style, which draws the round glass, sizes the symbol
    /// as its neighbours' and dims it with the window. Anywhere else the label is the whole look.
    public init(
        arrowEdge: Edge = .bottom,
        minWidth: CGFloat = Size.sizeMenu,
        isDisabled: Bool = false,
        inToolbar: Bool = false,
        @ViewBuilder label: @escaping (_ isOpen: Bool) -> Label,
        @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> Content
    ) {
        self.arrowEdge = arrowEdge
        self.minWidth = minWidth
        self.isDisabled = isDisabled
        self.inToolbar = inToolbar
        self.label = label
        self.content = content
    }

    /// A Mac popover opens on the side its caller names. On iPhone and iPad the same edge puts the arrow, not the card, on
    /// that side, so a menu near the top of the screen opened upward into the space under the status bar and lost its
    /// last rows. There the system picks the side with room, as it does for every other popover.
    private var popoverArrowEdge: Edge? {
        #if os(macOS)
        arrowEdge
        #else
        nil
        #endif
    }

    private var button: some View {
        Button {
            PurlayFocus.clear()
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                isOpen.toggle()
            }
        } label: {
            label(isOpen)
        }
    }

    public var body: some View {
        Group {
            if inToolbar { button } else { button.buttonStyle(.plain) }
        }
        .disabled(isDisabled)
        .popover(isPresented: $isOpen, arrowEdge: popoverArrowEdge) {
            PurlayDropdownSurface(arrowEdge: arrowEdge, minWidth: minWidth) {
                content {
                    withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                        isOpen = false
                    }
                }
            }
        }
    }
}

private struct PurlayDropdownSurface<Content: View>: View {
    let arrowEdge: Edge
    let minWidth: CGFloat
    @ViewBuilder let content: () -> Content

    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var revealAnchor: UnitPoint {
        switch arrowEdge {
        case .top: .bottom
        case .bottom: .top
        case .leading: .trailing
        case .trailing: .leading
        }
    }

    private var initialOffsetY: CGFloat {
        guard !reduceMotion else { return 0 }
        switch arrowEdge {
        case .bottom: return -6
        case .top: return 6
        case .leading, .trailing: return 0
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space0_5) {
            content()
        }
        .padding(Spacing.space1_5)
        .frame(minWidth: minWidth, alignment: .leading)
        .opacity(revealed ? 1 : 0)
        .scaleEffect(revealed ? 1 : (reduceMotion ? 1 : 0.96), anchor: revealAnchor)
        .offset(y: revealed ? 0 : initialOffsetY)
        .presentationBackground(Brand.workSurface)
        .presentationCompactAdaptation(.popover)
        .onAppear {
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                revealed = true
            }
        }
        .onDisappear {
            revealed = false
        }
    }
}

/// Interactive row inside `PurlayDropdownMenu` with pointer hover feedback, optional icon, and active checkmark.
public struct PurlayDropdownItem<Label: View>: View {
    private let systemImage: String?
    private let iconTint: Color?
    private let isSelected: Bool
    private let role: ButtonRole?
    private let isDisabled: Bool
    private let action: () -> Void
    private let label: Label

    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        systemImage: String? = nil,
        iconTint: Color? = nil,
        isSelected: Bool = false,
        role: ButtonRole? = nil,
        isDisabled: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.systemImage = systemImage
        self.iconTint = iconTint
        self.isSelected = isSelected
        self.role = role
        self.isDisabled = isDisabled
        self.action = action
        self.label = label()
    }

    private var rowMinHeight: CGFloat {
        #if os(macOS)
        return Size.sizeRow
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var resolvedIconColor: Color {
        if isDisabled { return Brand.disabledInk }
        if role == .destructive { return Brand.dangerText }
        if let iconTint { return iconTint }
        if isSelected { return Brand.accentText }
        return hovered ? Brand.ink : Brand.inkMuted
    }

    private var hoverFill: Color {
        role == .destructive ? Brand.dangerSubtle : Brand.workHover
    }

    private var labelForeground: Color {
        if isDisabled { return Brand.disabledInk }
        return role == .destructive ? Brand.dangerText : Brand.ink
    }

    public var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: Spacing.space2) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .purlayFont(Typography.control, weight: .regular)
                        .foregroundStyle(resolvedIconColor)
                        .frame(width: Size.sizeIconMd)
                        .accessibilityHidden(true)
                }

                label
                    .purlayFont(Typography.control, weight: isSelected ? .semibold : .regular)
                    .foregroundStyle(labelForeground)
                    .lineLimit(1)

                Spacer(minLength: Spacing.space2)

                if isSelected {
                    Image(systemName: "checkmark")
                        .purlayFont(Typography.fine, weight: .semibold)
                        .foregroundStyle(isDisabled ? Brand.disabledInk : Brand.accentText)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Spacing.space2_5)
            .frame(maxWidth: .infinity, minHeight: rowMinHeight, alignment: .leading)
            .background(
                hovered && !isDisabled ? hoverFill : .clear,
                in: .rect(cornerRadius: Radius.radiusControl)
            )
            .contentShape(.rect(cornerRadius: Radius.radiusControl))
        }
        .buttonStyle(PurlayDropdownRowButtonStyle())
        .disabled(isDisabled)
        .onHover { hovering in
            hovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovered)
    }
}

/// Hairline separator between logical groups in `PurlayDropdownMenu`.
public struct PurlayDropdownDivider: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Brand.borderSubtle)
            .frame(height: Stroke.strokeHairline)
            .padding(.vertical, Spacing.space1)
            .padding(.horizontal, Spacing.space1)
    }
}

/// Section caption inside `PurlayDropdownMenu`.
public struct PurlayDropdownSectionHeader<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .purlayFont(Typography.fine, weight: .semibold)
            .foregroundStyle(Brand.inkSubtle)
            .padding(.horizontal, Spacing.space2_5)
            .padding(.top, Spacing.space1_5)
            .padding(.bottom, Spacing.space0_5)
    }
}

private struct PurlayDropdownRowButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed ? Brand.buttonPress : .clear,
                in: .rect(cornerRadius: Radius.radiusControl)
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
