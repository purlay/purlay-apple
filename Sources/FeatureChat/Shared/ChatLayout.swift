import SwiftUI

/// The feature's measures, named once.
enum ChatLayout {
    /// The widest a line of messages or the composer grows on a wide screen (an iPad's), so a line stays readable.
    static let readableWidth: CGFloat = 680
}

extension View {
    /// Subtle pointer hover highlight on iPadOS while keeping macOS builds clean.
    @ViewBuilder
    func purlayPointerHover() -> some View {
        #if os(iOS)
        hoverEffect(.highlight)
        #else
        self
        #endif
    }
}
