import XCTest

/// A link's card opens the page in Safari's own sheet, not in a web view of the app's (NFR-SEC).
@MainActor
final class LinkCardUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testALinksCardOpensSafarisSheet() {
        let app = XCUIApplication.openedDemo()

        app.openConversation("launch-campaign")
        let open = app.buttons["Open in App"].firstMatch
        app.expect(open, "the link has no card")
        open.tap()

        // Safari's sheet runs outside the app: its own controls are what shows that it is Safari's.
        let safari = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format:
                        "identifier IN {'SFSafariView', 'OpenInSafariButton', 'TopBrowserBar', 'BottomBrowserToolbar'}")
            ).firstMatch
        let appeared = safari.waitForExistence(timeout: Wait.safarisFirstLaunch)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
        XCTAssertTrue(appeared, "no Safari controls; \(whatBecameOf(open, in: app))")
    }

    /// Tells a lost press from a late Safari.
    private func whatBecameOf(_ card: XCUIElement, in app: XCUIApplication) -> String {
        guard card.exists else { return "the card is gone too; \(app.whatIsOnTheScreen)" }
        return card.isHittable
            ? "the card still takes a press, so no sheet opened"
            : "a sheet covers the card, so Safari has not drawn in it"
    }
}
