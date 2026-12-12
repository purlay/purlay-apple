import PurlayContract
import PurlayDesign
import PurlayTokens
import SwiftUI

/// Compact circular avatar showing deterministic palette fill and user initials.
struct ProjectAvatarChip: View {
    let user: User
    var diameter: Double = Size.sizeFaceSm
    var showName: Bool = false
    var displayNameOverride: String?

    var body: some View {
        HStack(spacing: Spacing.space1_5) {
            Text(ProjectPersonLookup.initials(for: user))
                .font(.system(size: max(9.5, diameter * 0.42), weight: .semibold))
                .minimumScaleFactor(0.65)
                .lineLimit(1)
                .foregroundStyle(Brand.ink)
                .frame(width: diameter, height: diameter)
                .background(Brand.avatar(for: user.id.value), in: .circle)
                .accessibilityHidden(showName)

            if showName {
                Text(displayNameOverride ?? user.displayName)
                    .font(.system(size: Typography.control.size, weight: .medium))
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(user.displayName)
    }
}
