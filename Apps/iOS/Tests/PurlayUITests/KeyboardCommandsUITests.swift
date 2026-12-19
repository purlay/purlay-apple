import UIKit
import XCTest

/// The iPad's keyboard commands reach the workspace in front: ⌘N makes what the place makes, and the places' keys go there.
@MainActor
final class KeyboardCommandsUITests: XCTestCase {
    func testCommandKeysActWhereThePersonIs() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("the sidebar and its keyboard commands are the iPad's")
        }
        // Landscape, so the sidebar stays beside the page it opens.
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchEnvironment["PURLAY_DEMO_SIGNED_IN"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(labelled("Inbox", in: app).waitForExistence(timeout: 15), "the sidebar never appeared")

        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["New Message"].waitForExistence(timeout: 5), "⌘N in Inbox made no message")
        app.buttons["Close"].firstMatch.tap()

        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(
            app.navigationBars["Open Questions"].waitForExistence(timeout: 5), "⌘2 did not open the questions")

        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5), "⌘K did not open Search")

        let project = labelled("PRJ · Purlay Mobile 2.4", in: app)
        XCTAssertTrue(project.waitForExistence(timeout: 5), "the sidebar listed no project")
        project.tap()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["New Work Item"].waitForExistence(timeout: 5), "⌘N in a project made no item")
    }

    private func labelled(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
}
