import PurlayDesign
import PurlayTokens
import SwiftUI

/// Whether a page's own title has scrolled under the bars above it, so the navigation bar shows it instead and the
/// person still sees where they are.
enum ScrolledTitle {
    /// `visibleTop` is the content's first point not under a bar; `titleBottom` is the title's bottom edge in the same
    /// content coordinates, zero until it is measured.
    static func showsInBar(visibleTop: CGFloat, titleBottom: CGFloat) -> Bool {
        titleBottom > 0 && visibleTop >= titleBottom
    }
}

extension View {
    /// Puts `title` in the navigation bar while `isShown`, the way a large title collapses into it. On the Mac the
    /// window's own title already says where the person is, so nothing is added.
    func scrolledTitleInBar(_ title: String, isShown: Bool) -> some View {
        modifier(ScrolledTitleBarItem(title: title, isShown: isShown))
    }
}

private struct ScrolledTitleBarItem: ViewModifier {
    let title: String
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        #if os(iOS)
        // Inline, so the item takes the bar's own height rather than opening a large title's room above the page.
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                        .opacity(isShown ? 1 : 0)
                        .accessibilityHidden(!isShown)
                        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isShown)
                }
            }
        #else
        content
        #endif
    }
}
