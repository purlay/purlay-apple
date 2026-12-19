import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// The Blocked chip on a row whose item waits on open work (D-413): a lock and the word, the count past one, a sentence
/// for a screen reader and one tooltip that names the first blocker. The same on the List, My work and Done lately.
struct WorkItemBlockedChip: View {
    let blockedBy: BlockedBy

    var body: some View {
        HStack(spacing: Spacing.space1) {
            PurlayStatusPill(
                Text(ProjectsWords.blockedWork),
                tone: .red,
                showDot: false,
                systemImage: "hand.raised.fill"
            )

            if blockedBy.count > 1 {
                Text(blockedBy.count, format: .number)
                    .font(.system(size: Typography.fine.size, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Brand.dangerText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(sentence))
        .help(Text(ProjectsWords.blockedWaitsOn(blockedBy.first.title)))
    }

    private var sentence: LocalizedStringResource {
        if blockedBy.count > 1 {
            ProjectsWords.blockedByMore(blockedBy.first.title, blockedBy.count - 1)
        } else {
            ProjectsWords.blockedBy(blockedBy.first.title)
        }
    }
}
