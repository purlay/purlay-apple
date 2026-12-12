import PurlayDesign
import PurlayTokens
import SwiftUI

/// Centered empty-state card with optional primary call-to-action button.
struct ProjectsEmptyStateCard: View {
    let systemImage: String
    let title: LocalizedStringResource
    let description: LocalizedStringResource
    var actionTitle: LocalizedStringResource?
    var action: (() -> Void)?

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: Spacing.space3) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(Brand.accentText)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(Brand.ink)
                .multilineTextAlignment(.center)

            Text(description)
                .font(.callout)
                .foregroundStyle(Brand.inkMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Size.sizeToastWide)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                }
                .purlayActionButton(.primary, shape: .capsule)
                .padding(.top, Spacing.space1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.space8)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                    lineWidth: Stroke.strokeHairline
                )
        }
        .purlayTokenShadow(Shadows.shadowWorkCard, intensity: 0.16)
    }
}
