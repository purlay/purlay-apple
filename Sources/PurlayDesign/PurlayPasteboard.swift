import SwiftUI

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// The system's general pasteboard, the same on every platform, so a feature copies text without asking which one it runs on.
@MainActor
public enum PurlayPasteboard {
    /// Puts `text` on the general pasteboard as plain text, in place of what was there.
    public static func copy(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}

/// What the pointer's click was made with, for a choice that ⌘ or ⇧ widens (D-416). Only a Mac reports a click's keys to a
/// button's action; elsewhere none is held.
@MainActor
public enum PurlayPointer {
    /// The modifier keys held now: ⌘ and ⇧ on a Mac, none on a touch screen.
    public static var heldModifiers: EventModifiers {
        #if canImport(AppKit)
        let flags = NSEvent.modifierFlags
        var held: EventModifiers = []
        if flags.contains(.command) { held.insert(.command) }
        if flags.contains(.shift) { held.insert(.shift) }
        return held
        #else
        return []
        #endif
    }
}

extension View {
    /// The pointer's hover lift on an iPad's card; a Mac draws its own hover edge, so there it changes nothing.
    public func purlayCardHoverEffect() -> some View {
        #if os(iOS)
        hoverEffect(.lift)
        #else
        self
        #endif
    }
}
