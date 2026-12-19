import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// A short word after a change of days or a copy, with the way back when there is one. The project page shows it at the
/// foot of the screen, so it is in sight wherever the Timeline or the Calendar has been scrolled to (IPD-09).
struct ProjectsUndoNotice: Identifiable {
    let id = UUID()
    let message: LocalizedStringResource
    let undo: (@MainActor () -> Void)?
}

/// The short word after a change of days, with Undo when there is a way back: the Timeline's and the Calendar's (IPD-09).
struct ProjectsUndoBanner: View {
    let message: LocalizedStringResource
    /// Nil for a word with nothing to undo (a copied ID).
    let onUndo: (() -> Void)?
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: Spacing.space3) {
            Text(message)
                .font(.callout)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onUndo {
                Button(action: onUndo) {
                    Text(ProjectsWords.timelineUndo)
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel(Text(EngineWords.dismiss))
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: Size.sizeToastWide)
        .purlaySurface(.notice, in: .rect(cornerRadius: Radius.radius3))
        .accessibilityElement(children: .contain)
    }
}
