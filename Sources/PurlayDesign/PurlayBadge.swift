import PurlayTokens
import SwiftUI

/// Compact tonal count or key badge.
public struct PurlayBadge: View {
    private let text: Text
    private let prominent: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ text: Text, prominent: Bool = false) {
        self.text = text
        self.prominent = prominent
    }

    private var badgeFont: Font {
        #if os(macOS)
        .system(size: Typography.fine.size, weight: .semibold)
        #else
        .caption2.weight(.semibold)
        #endif
    }

    private var foregroundColor: Color {
        if prominent { return Brand.onAccent }
        return contrast == .increased ? Brand.ink : Brand.pillNeutralInk
    }

    private var borderColor: Color {
        if prominent { return .clear }
        return contrast == .increased ? Brand.borderStrong : Brand.pillNeutralEdge
    }

    public var body: some View {
        text
            .font(badgeFont)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, 2.5)
            .background(prominent ? Brand.accent : Brand.pillNeutralBg, in: .capsule)
            .overlay {
                if !prominent {
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: Stroke.strokeHairline)
                        .allowsHitTesting(false)
                }
            }
    }
}
