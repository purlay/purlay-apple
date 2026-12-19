import SwiftUI

extension View {
    /// A list row's separator from where the row's words begin. The system starts it under a row's first text after an icon,
    /// so a row whose only icon is on its last line (a reminder's bell, a send's clock) drew it indented under nothing.
    func separatorFromRowLeadingEdge() -> some View {
        alignmentGuide(.listRowSeparatorLeading) { dimensions in dimensions[.leading] }
    }
}
