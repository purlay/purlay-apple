import PurlayDesign
import PurlayTokens
import SwiftUI

/// Hover-aware capsule chrome for `Menu` triggers matching `PurlayActionButtonStyle`.
struct ProjectsMenuChipLabel<Content: View>: View {
    var isActive: Bool = false
    var isProminent: Bool = false
    var compact: Bool = false
    var minHeight: Double
    @ViewBuilder var content: () -> Content

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var fillColor: Color {
        if isProminent {
            return isHovered ? Brand.accentHover : Brand.accent
        }
        if isActive {
            return Brand.accentSubtle
        }
        return isHovered ? Brand.workHover : Brand.workSurface
    }

    private var foregroundColor: Color {
        if isProminent { return Brand.onAccent }
        if isActive { return Brand.accentText }
        return isHovered ? Brand.ink : Brand.inkMuted
    }

    private var strokeColor: Color {
        if isProminent { return isHovered ? Brand.onAccent.opacity(0.24) : .clear }
        if isActive { return Brand.accentText.opacity(0.4) }
        if contrast == .increased { return Brand.borderStrong }
        return isHovered ? Brand.buttonEdgeHover : Brand.workBorder
    }

    var body: some View {
        content()
            // Grows with the person's text size on iOS, as the chips beside it do; fixed on the Mac.
            .purlayFont(
                size: compact ? Typography.control.size : 13.5,
                weight: isProminent || isActive ? .semibold : .medium
            )
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, compact ? Spacing.space3_5 : Spacing.space4)
            .frame(minHeight: minHeight)
            .background(fillColor, in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(strokeColor, lineWidth: Stroke.strokeHairline)
            }
            .contentShape(.capsule)
            .onHover { hovering in
                isHovered = hovering
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isActive)
    }
}
