import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// The No Dates switch the Timeline and the Calendar share: it shows or hides their tray of undated items, with the count
/// beside the words, in the bar's own capsule button (filled while the tray is open, so on and off differ by more than
/// colour: the badge's fill changes too, and VoiceOver reads the switch's state).
struct NoDatesToggle: View {
    @Binding var isOn: Bool
    let count: Int

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: Spacing.space1_5) {
                Image(systemName: "tray")
                    .accessibilityHidden(true)
                Text(ProjectsWords.noDates)
                PurlayBadge(Text(verbatim: "\(count)"), prominent: isOn)
                    .accessibilityHidden(true)
            }
        }
        .toggleStyle(.button)
        .purlayActionButton(isOn ? .primary : .secondary, compact: true, shape: .capsule)
        .accessibilityValue(Text(ProjectsWords.undatedCount(count)))
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }
}
