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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var cardPadding: Double {
        #if os(macOS)
        return Spacing.space4
        #else
        return horizontalSizeClass == .compact ? Spacing.space3 : Spacing.space4
        #endif
    }

    /// The mark beside the title at the usual sizes; at an accessibility size the title takes the tile's full width,
    /// so its words wrap on their own boundaries instead of breaking inside a word.
    private var headerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space2))
            : AnyLayout(HStackLayout(spacing: Spacing.space2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2_5) {
            headerLayout {
                Image(systemName: systemImage)
                    .purlayFont(Typography.control, weight: .semibold)
                    .foregroundStyle(tone.ink)
                    .frame(width: 30, height: 30)
                    .background(tone.background, in: .circle)
                    .accessibilityHidden(true)

                Text(title)
                    .purlayFont(Typography.control, weight: .medium)
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text(value, format: .number)
                .purlayFont(size: 28, weight: .bold)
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
