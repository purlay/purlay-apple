import XCTest

/// QA pin (qa/ux-open-items): a keyboard command must not throw away a sheet the person is typing in. ⌘N over an open
/// New Item sheet with a title typed makes a new request (a fresh id for `.sheet(item:)`), which replaces the sheet and
/// drops the title without the discard question the sheet's Cancel asks.
@MainActor
final class KeyboardCommandsQAUITests: XCTestCase {
    func testCommandNOverATypedSheetKeepsWhatWasTyped() throws {
        guard XCUIApplication.isPad else {
            throw XCTSkip("the keyboard commands are proved on the iPad")
        }
        let app = XCUIApplication.openedDemo()

        let project = app.labelled("PRJ · Purlay Mobile 2.4")
        app.expect(project, "the sidebar listed no project")
        app.revealInSidebar(project)
        project.tap()
        app.typeKey("n", modifierFlags: .command)
        app.expect(app.navigationBars["New Item"], "⌘N in a project made no item")

        let title = app.textFields.firstMatch
        app.expect(title, "the form has no title")
        title.tap()
        title.typeText("Keep me")
        XCTAssertEqual(title.value as? String, "Keep me")

        app.typeKey("n", modifierFlags: .command)
        // Either the command does nothing over the sheet, or it asks first; the typed title must still be there.
        _ = app.navigationBars["New Item"].waitForExistence(timeout: Wait.absence)
        let after = app.textFields.firstMatch
        app.expect(after, "the sheet is gone")
        XCTAssertEqual(after.value as? String, "Keep me", "⌘N over a typed sheet threw the title away")
    }

}
