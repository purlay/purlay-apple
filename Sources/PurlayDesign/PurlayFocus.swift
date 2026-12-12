import SwiftUI

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// Platform-agnostic helper to dismiss keyboard/search focus when clicking empty canvas space or opening menus.
@MainActor
public enum PurlayFocus {
    public static func clear() {
        #if canImport(AppKit)
        NSApp.keyWindow?.makeFirstResponder(nil)
        #elseif canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }
}

extension View {
    /// Places a non-stealing tap target behind scrollable content so clicking empty space runs `action` without
    /// interfering with buttons, rows, or text fields above it.
    public func purlayCanvasBackgroundTap(minHeight: CGFloat? = nil, action: @escaping () -> Void) -> some View {
        frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: action)
            }
    }
}
