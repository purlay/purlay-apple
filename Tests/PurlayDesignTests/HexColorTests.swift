import PurlayTokens
import SwiftUI
import Testing

@testable import PurlayDesign

/// One reading of `0xRRGGBB` for the whole app: the tokens', which the mark and the Welcome field draw through too.
@Suite("a logo colour written in hex")
struct HexColorTests {
    // On the main actor: a colour that follows the appearance is resolved through AppKit or UIKit, which wait for it.
    @Test("is the token reading of its light value in light and of its dark value in dark")
    @MainActor
    func followsTheAppearance() {
        let pairs: [(light: UInt32, dark: UInt32)] = [
            (0x000000, 0xFFFFFF), (0x0750DC, 0x0B72EC), (0x7CC4F8, 0xBFE1FB),
        ]
        for pair in pairs {
            for (scheme, hex) in [(ColorScheme.light, pair.light), (.dark, pair.dark)] {
                var environment = EnvironmentValues()
                environment.colorScheme = scheme
                let drawn = Color(light: pair.light, dark: pair.dark).resolve(in: environment)
                let token = RGBA(hex: hex)
                for (channel, expected) in [
                    (drawn.red, token.red), (drawn.green, token.green), (drawn.blue, token.blue),
                ] {
                    #expect(abs(Double(channel) - expected) <= 1.0 / 255, "\(hex), \(scheme)")
                }
            }
        }
    }
}
