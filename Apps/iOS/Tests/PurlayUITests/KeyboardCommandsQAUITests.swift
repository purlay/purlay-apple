import UIKit
import XCTest

/// QA pin (qa/ux-open-items): a keyboard command must not throw away a sheet the person is typing in. ⌘N over an open
/// New Work Item sheet with a title typed makes a new request (a fresh id for `.sheet(item:)`), which replaces the sheet and
/// drops the title without the discard question the sheet's Cancel asks.
@MainActor
final class KeyboardCommandsQAUITests: XCTestCase {
    func testCommandNOverATypedSheetKeepsWhatWasTyped() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("the keyboard commands are proved on the iPad")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchEnvironment["PURLAY_DEMO_SIGNED_IN"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let project = labelled("PRJ · Purlay Mobile 2.4", in: app)
        XCTAssertTrue(project.waitForExistence(timeout: 15), "the sidebar listed no project")
        project.tap()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["New Work Item"].waitForExistence(timeout: 5), "⌘N in a project made no item")

        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Keep me")
        XCTAssertEqual(title.value as? String, "Keep me")

        app.typeKey("n", modifierFlags: .command)
        // Either the command does nothing over the sheet, or it asks first; the typed title must still be there.
        _ = app.navigationBars["New Work Item"].waitForExistence(timeout: 3)
        let after = app.textFields.firstMatch
        XCTAssertTrue(after.waitForExistence(timeout: 5))
        XCTAssertEqual(after.value as? String, "Keep me", "⌘N over a typed sheet threw the title away")
    }

    private func labelled(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
}
