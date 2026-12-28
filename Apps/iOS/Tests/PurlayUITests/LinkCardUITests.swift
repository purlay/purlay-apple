import XCTest

/// A link's card opens the page in Safari's own sheet, not in a web view of the app's (NFR-SEC).
@MainActor
final class LinkCardUITests: XCTestCase {
    /// Safari draws its sheet from a process of its own. The app presents the sheet at once, but where
    /// that process has never run (CI's simulator is new every time) its controls took 9 s on a fast Mac, and CI's runners are
    /// 2 to 4 times slower.
    private static let safarisFirstLaunch: TimeInterval = 60

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testALinksCardOpensSafarisSheet() {
        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchEnvironment["PURLAY_DEMO_SIGNED_IN"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // The iPad's sidebar stands beside the page it opens.
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        let ready = app.descendants(matching: .any)[isPad ? "workspace.switcher" : "account.menu"].firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 20), "the demo never opened")

        app.openConversation("launch-campaign")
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
        let appeared = safari.waitForExistence(timeout: Self.safarisFirstLaunch)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
        XCTAssertTrue(appeared, "no Safari controls; \(whatIsOnTheScreen(app, card: open))")
    }

    /// Tells a lost press from a late Safari in a few words: the log cuts a failure's message short, long before an element
    /// tree says it.
    private func whatIsOnTheScreen(_ app: XCUIApplication, card: XCUIElement) -> String {
        guard card.exists else { return "the card is gone too, app state \(app.state.rawValue)" }
        return card.isHittable
            ? "the card still takes a press, so no sheet opened"
            : "a sheet covers the card, so Safari has not drawn in it"
    }
}
