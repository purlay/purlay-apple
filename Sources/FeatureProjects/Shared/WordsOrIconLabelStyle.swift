import SwiftUI

/// A button's label as words and icon, or the icon alone where the words do not fit; VoiceOver still reads the words.
struct WordsOrIconLabelStyle: LabelStyle {
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            Label(configuration)
                .labelStyle(.iconOnly)
        } else {
            Label(configuration)
                .labelStyle(.titleAndIcon)
        }
    }
}
