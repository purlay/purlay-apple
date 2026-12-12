import PurlayDesign
import PurlayTokens
import SwiftUI

/// Executive metric tile used on the Projects Overview header.
struct OverviewKPICard: View {
    let title: LocalizedStringResource
    let value: Int
    let tone: PurlayTone
    let systemImage: String

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var cardPadding: Double {
        #if os(macOS)
        return Spacing.space4
        #else
        return horizontalSizeClass == .compact ? Spacing.space3 : Spacing.space4
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2_5) {
            HStack(spacing: Spacing.space2) {
                Image(systemName: systemImage)
                    .font(.system(size: Typography.control.size, weight: .semibold))
                    .foregroundStyle(tone.ink)
                    .frame(width: 30, height: 30)
                    .background(tone.background, in: .circle)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: Typography.control.size, weight: .medium))
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(value, format: .number)
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Brand.ink)
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                    lineWidth: Stroke.strokeHairline
                )
        }
        .purlayTokenShadow(Shadows.shadowWorkCard, intensity: 0.22)
        .accessibilityElement(children: .combine)
    }
}
