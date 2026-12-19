import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// What was just done, with Undo, for a few seconds above the page's bottom edge. VoiceOver hears it said, and gets longer to
/// reach Undo.
struct UndoBanner: View {
    let words: LocalizedStringResource
    let undo: () -> Void

    /// How long the banner stays: long enough to change one's mind, longer with VoiceOver, which has to find the button.
    static func duration(voiceOver: Bool) -> Duration { voiceOver ? .seconds(12) : .seconds(6) }

    var body: some View {
        HStack(spacing: Spacing.space2) {
            Text(words)
                .font(.callout)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: undo) {
                Text(Words.undo)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Brand.accentText)
                    .padding(.horizontal, Spacing.space2)
                    .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("undo.banner.undo")
        }
        .padding(.leading, Spacing.space5)
        .padding(.trailing, Spacing.space2)
        .padding(.vertical, Spacing.space1)
        .purlaySurface(.notice, in: .rect(cornerRadius: Radius.radiusXl, style: .continuous))
        .accessibilityElement(children: .contain)
        .onAppear {
            AccessibilityNotification.Announcement(String(localized: words)).post()
        }
    }
}
