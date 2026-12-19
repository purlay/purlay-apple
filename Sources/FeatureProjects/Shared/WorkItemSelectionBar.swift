import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// The bulk bar along the foot of a List while rows are chosen (D-415): the count, Mark Complete, Assign to Me, Cancel.
struct WorkItemSelectionBar: View {
    let count: Int
    let onMarkComplete: () -> Void
    let onAssignToMe: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: Spacing.space2_5) {
            Text(ProjectsWords.selectedItemsCount(count))
                .font(.callout.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button(action: onMarkComplete) {
                Label {
                    Text(ProjectsWords.markComplete)
                } icon: {
                    Image(systemName: "checkmark.circle")
                }
            }
            .purlayActionButton(.primary, compact: true, shape: .capsule)

            Button(action: onAssignToMe) {
                Label {
                    Text(ProjectsWords.assignToMe)
                } icon: {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                }
            }
            .purlayActionButton(.secondary, compact: true, shape: .capsule)

            Button(action: onCancel) {
                Text(ProjectsWords.clearSelection)
            }
            .purlayActionButton(.ghost, compact: true, shape: .capsule)
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2_5)
        .purlaySurface(.floatingControl, in: .rect(cornerRadius: Radius.radiusOverlay))
        .padding(.horizontal, Spacing.space4)
        .padding(.bottom, Spacing.space2)
    }
}
