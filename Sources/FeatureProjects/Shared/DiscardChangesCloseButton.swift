import PurlayDesign
import PurlayWords
import SwiftUI

/// A sheet's Cancel that asks before it throws away what the person changed: with nothing changed it closes at once. The
/// sheet pairs it with `.interactiveDismissDisabled(hasChanges)`, so a swipe down or a tap outside cannot skip the question.
struct DiscardChangesCloseButton: View {
    let hasChanges: Bool
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    let onDiscard: () -> Void

    @State private var isConfirming = false

    var body: some View {
        PurlayCloseButton(Text(SharedWords.cancel)) {
            if hasChanges {
                isConfirming = true
            } else {
                onDiscard()
            }
        }
        .confirmationDialog(Text(title), isPresented: $isConfirming, titleVisibility: .visible) {
            Button(role: .destructive, action: onDiscard) {
                Text(ProjectsWords.discardItem)
            }
            Button(role: .cancel) {
            } label: {
                Text(ProjectsWords.keepEditing)
            }
        } message: {
            Text(message)
        }
    }
}
