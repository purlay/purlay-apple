import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Offers notices where they matter (the Inbox, which holds what they would announce), once: Turn On asks the system's
/// question, Not Now puts the card away on this device. Neither is asked again after an answer.
struct NotificationsCard: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let turnOn: () -> Void
    let notNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space3) {
            HStack(alignment: .top, spacing: Spacing.space3) {
                Image(systemName: "bell.badge")
                    .font(.title3)
                    .foregroundStyle(Brand.accentText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.space1) {
                    Text(Words.notificationsTitle)
                        .font(.headline)
                        .foregroundStyle(Brand.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(Words.notificationsDetail)
                        .font(.subheadline)
                        .foregroundStyle(Brand.quietInk(contrast))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.space2) { buttons }
                VStack(alignment: .leading, spacing: Spacing.space2) { buttons }
            }
        }
        .padding(Spacing.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface100, in: .rect(cornerRadius: Radius.radiusXl, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        Button(action: turnOn) {
            Text(Words.turnOnNotifications)
        }
        .purlayButton(.primary)
        .accessibilityIdentifier("notifications.turnOn")
        Button(action: notNow) {
            Text(Words.notNow)
        }
        .purlayButton(.secondary)
        .accessibilityIdentifier("notifications.notNow")
    }
}
