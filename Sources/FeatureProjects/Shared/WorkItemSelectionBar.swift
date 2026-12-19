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
        // Words never break inside a word: the actions drop their titles to icons where they do not fit, and at a
        // large text size the count takes its own line above them.
        ViewThatFits(in: .horizontal) {
            bar(iconsOnly: false)
            bar(iconsOnly: true)
            VStack(alignment: .leading, spacing: Spacing.space2) {
                countText
                HStack(spacing: Spacing.space2_5) {
                    actions(iconsOnly: true)
                }
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2_5)
        .purlaySurface(.floatingControl, in: .rect(cornerRadius: Radius.radiusOverlay))
        .padding(.horizontal, Spacing.space4)
        .padding(.bottom, Spacing.space2)
    }

    private var countText: some View {
        Text(ProjectsWords.selectedItemsCount(count))
            .font(.callout.weight(.semibold))
            .foregroundStyle(Brand.ink)
            .lineLimit(1)
            .fixedSize()
    }

    private func bar(iconsOnly: Bool) -> some View {
        HStack(spacing: Spacing.space2_5) {
            countText
            Spacer(minLength: 0)
            actions(iconsOnly: iconsOnly)
        }
    }

    @ViewBuilder
    private func actions(iconsOnly: Bool) -> some View {
        Button(action: onMarkComplete) {
            Label {
                Text(ProjectsWords.markComplete)
            } icon: {
                Image(systemName: "checkmark.circle")
            }
            .labelStyle(SelectionLabelStyle(iconOnly: iconsOnly))
        }
        .purlayActionButton(.primary, compact: true, shape: iconsOnly ? .circle : .capsule)
        .fixedSize()

        Button(action: onAssignToMe) {
            Label {
                Text(ProjectsWords.assignToMe)
            } icon: {
                Image(systemName: "person.crop.circle.badge.checkmark")
            }
            .labelStyle(SelectionLabelStyle(iconOnly: iconsOnly))
        }
        .purlayActionButton(.secondary, compact: true, shape: iconsOnly ? .circle : .capsule)
        .fixedSize()

        Button(action: onCancel) {
            Label {
                Text(ProjectsWords.clearSelection)
            } icon: {
                Image(systemName: "xmark")
            }
            .labelStyle(SelectionLabelStyle(iconOnly: iconsOnly, iconWithTitle: false))
        }
        .purlayActionButton(.ghost, compact: true, shape: iconsOnly ? .circle : .capsule)
        .fixedSize()
    }
}

/// An action's words beside its icon, or its icon alone where the words do not fit; VoiceOver reads the words.
private struct SelectionLabelStyle: LabelStyle {
    let iconOnly: Bool
    /// Cancel says its word alone where there is room, as it always has.
    var iconWithTitle = true

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            Label(configuration)
                .labelStyle(.iconOnly)
        } else if iconWithTitle {
            Label(configuration)
                .labelStyle(.titleAndIcon)
        } else {
            Label(configuration)
                .labelStyle(.titleOnly)
        }
    }
}
