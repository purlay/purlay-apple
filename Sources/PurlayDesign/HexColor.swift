import PurlayTokens
import SwiftUI

extension Color {
    /// One of the logo's colours, from its two `0xRRGGBB` values: it follows the appearance as a token does, and each value is
    /// read as the tokens read it.
    init(light: UInt32, dark: UInt32) {
        let dark = RGBA(hex: dark)
        self.init(TokenColor(name: "logo", light: RGBA(hex: light), dark: dark, midnight: dark))
    }
}
