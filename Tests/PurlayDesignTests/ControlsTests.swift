import SwiftUI
import Testing

@testable import PurlayDesign

@MainActor
@Suite("controls")
struct ControlsTests {
    @Test("notices stack one above the other, 8 points apart, on every OS")
    func noticesStack() throws {
        let stack = PurlayNoticeStack {
            Color.red.frame(width: 40, height: 20)
            Color.red.frame(width: 40, height: 30)
        }
        let image = try #require(ImageRenderer(content: stack).cgImage)
        #expect(image.width == 40)
        #expect(image.height == 20 + 8 + 30)
    }

    @Test("glass group renders its children without adding layout space")
    func glassGroupRenders() throws {
        let group = PurlayGlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                Color.blue.frame(width: 24, height: 24)
                Color.green.frame(width: 24, height: 24)
            }
        }
        let image = try #require(ImageRenderer(content: group).cgImage)
        #expect(image.width == 56)
        #expect(image.height == 24)
    }

    @Test("interactive surface does not inflate layout size")
    func interactiveSurfaceLayout() throws {
        let view = Color.blue
            .frame(width: 44, height: 44)
            .purlayInteractiveSurface(.floatingControl, in: Circle())
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 44)
        #expect(image.height == 44)
    }
}
