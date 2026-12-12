import PurlayDesign
import PurlayTokens
import SwiftUI

/// Capsule filter toggle chip with pointer hover feedback and accessible selection traits.
struct FilterChipToggle: View {
    let title: LocalizedStringResource
    let systemImage: String
    @Binding var isSelected: Bool
    var minHeight: Double = 34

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
        Button {
            isSelected.toggle()
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.system(size: Typography.control.size, weight: .medium))
            .foregroundStyle(isSelected ? Brand.accentText : (isHovered ? Brand.ink : Brand.inkMuted))
            .padding(.horizontal, Spacing.space3_5)
            .frame(minHeight: minHeight)
            .background(fillColor, in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(borderColor, lineWidth: Stroke.strokeHairline)
            }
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
