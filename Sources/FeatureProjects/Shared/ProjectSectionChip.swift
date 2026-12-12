import PurlayDesign
import PurlayTokens
import SwiftUI

/// Pill tab button inside `ProjectSectionPickerBar` with pointer hover and accessible selection traits.
struct ProjectSectionChip: View {
    let title: LocalizedStringResource
    let systemImage: String
    let isSelected: Bool
    let minHeight: Double
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var fillColor: Color {
        if isSelected { return Brand.accentSubtle }
        return isHovered ? Brand.workHover : Brand.workSurface
    }

    private var borderColor: Color {
        if isSelected { return Brand.accentText.opacity(0.4) }
        if contrast == .increased { return Brand.borderStrong }
        return isHovered ? Brand.controlEdgeHover : Brand.workBorder
    }

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.callout.weight(isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? Brand.accentText : (isHovered ? Brand.ink : Brand.inkMuted))
            .padding(.horizontal, Spacing.space3)
            .frame(minHeight: 34)
            .background(fillColor, in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(borderColor, lineWidth: Stroke.strokeHairline)
            }
            .frame(minHeight: minHeight)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
