import PurlayTokens
import SwiftUI

/// Cross-platform notice banner styled with `SurfaceRole.notice` and accessible high-contrast dismiss affordance.
public struct PurlayNoticeBanner: View {
    private let message: Text
    private let dismissLabel: Text
    private let onDismiss: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    public init(message: Text, dismissLabel: Text, onDismiss: @escaping () -> Void) {
        self.message = message
        self.dismissLabel = dismissLabel
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(spacing: Spacing.space3) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Brand.accentText)
                .accessibilityHidden(true)
            message
                .font(.callout)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel(dismissLabel)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .purlaySurface(.notice, in: .rect(cornerRadius: Radius.radius3))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radius3)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                    lineWidth: Stroke.strokeHairline
                )
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }
}
