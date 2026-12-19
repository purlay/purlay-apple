#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The one seam that copies plain text to the system pasteboard (UIPasteboard on iOS, NSPasteboard on macOS).
public enum PurlayPasteboard {
    @MainActor
    public static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
