import XCTest

/// A link's card opens the page in Safari's own sheet, not in a web view of the app's (NFR-SEC).
@MainActor
final class LinkCardUITests: XCTestCase {
    func testALinksCardOpensSafarisSheet() {
        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchEnvironment["PURLAY_DEMO_SIGNED_IN"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let channel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'chat.channel.' AND label CONTAINS 'launch-campaign'"))
            .firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 15), "the demo's channel never appeared")
        channel.tap()
        let open = app.buttons["Open in App"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "the link has no card")
        open.tap()

        // Safari's sheet runs outside the app: its own controls are what shows that it is Safari's.
        let safari = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format:
                        "identifier IN {'SFSafariView', 'OpenInSafariButton', 'TopBrowserBar', 'BottomBrowserToolbar'}")
            ).firstMatch
        XCTAssertTrue(safari.waitForExistence(timeout: 10), app.debugDescription)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
    }
}
