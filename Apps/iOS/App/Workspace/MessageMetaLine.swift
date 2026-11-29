import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// Who said a message, where and when, above its text: on one line while that fits, and stacked where it does not (a long
/// name, the accessibility text sizes), so nothing is squeezed into a column of letters.
struct MessageMetaLine: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let sender: String
    /// A message already read says its sender quietly.
    var isQuiet = false
    let channel: Channel?
    let date: Date

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                name
                place
                Spacer(minLength: Spacing.space2)
                time
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                    place
                    time
                }
            }
            // The largest text sizes: each on its own line, so the channel and the time are not cut short for each other.
            VStack(alignment: .leading, spacing: 2) {
                name
                place
                time
            }
        }
    }

    private var name: some View {
        Text(verbatim: sender)
            .font(.subheadline.weight(isQuiet ? .regular : .semibold))
            .foregroundStyle(isQuiet ? Brand.quietInk(contrast) : Brand.ink)
            .lineLimit(1)
    }

    @ViewBuilder
    private var place: some View {
        if let channel, channel.type != .directMessage {
            Text(verbatim: "#\(channel.title)")
                .font(.caption)
                .foregroundStyle(Brand.subtleInk(contrast))
                .lineLimit(1)
        }
    }

    private var time: some View {
        // A time alone means today; an older message says its day.
        Text(
            date,
            format: Calendar.current.isDateInToday(date)
                ? .dateTime.hour().minute() : .dateTime.day().month(.abbreviated).hour().minute()
        )
        .font(.caption.monospacedDigit())
        .foregroundStyle(Brand.subtleInk(contrast))
        .lineLimit(1)
    }
}
