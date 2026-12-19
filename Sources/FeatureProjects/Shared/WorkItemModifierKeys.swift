#if os(macOS)
import AppKit
#endif

/// Whether Shift is held at the moment of a click. Only a desk has a pointer's modifiers; a touch screen has none.
@MainActor
enum WorkItemModifierKeys {
    static var isShiftHeld: Bool {
        #if os(macOS)
        NSEvent.modifierFlags.contains(.shift)
        #else
        false
        #endif
    }
}
