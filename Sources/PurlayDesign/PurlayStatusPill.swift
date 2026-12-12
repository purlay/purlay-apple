import PurlayTokens
import SwiftUI

/// Tonal capsule pill with optional dot indicator and crisp hairline border.
public struct PurlayStatusPill: View {
    private let text: Text
    private let tone: PurlayTone
    private let showDot: Bool
    private let systemImage: String?
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ text: Text, tone: PurlayTone = .neutral, showDot: Bool = true, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.showDot = showDot
        self.systemImage = systemImage
    }

    private var pillFont: Font {
        #if os(macOS)
        .system(size: Typography.fine.size, weight: .medium)
        #else
        .caption2.weight(.medium)
        #endif
    }

    private var iconFont: Font {
        #if os(macOS)
        .system(size: Typography.fine.size, weight: .semibold)
        #else
        .caption2.weight(.semibold)
        #endif
    }

    public var body: some View {
        HStack(spacing: Spacing.space1_5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(iconFont)
                    .foregroundStyle(tone.ink)
                    .accessibilityHidden(true)
            } else if showDot {
                Circle()
                    .fill(tone.dot)
                    .frame(width: Size.sizeGlyphSm, height: Size.sizeGlyphSm)
                    .accessibilityHidden(true)
            }
            text
                .font(pillFont)
                .foregroundStyle(tone.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.space2_5)
        .padding(.vertical, Spacing.space0_75)
        .background(tone.background, in: .capsule)
        .overlay {
            Capsule()
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : tone.edge,
                    lineWidth: Stroke.strokeHairline
                )
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
    }
}
