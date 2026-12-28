import XCTest

/// The iPad's keyboard commands reach the workspace in front: ⌘N makes what the place makes, and the places' keys go there.
@MainActor
final class KeyboardCommandsUITests: XCTestCase {
    func testCommandKeysActWhereThePersonIs() throws {
        guard XCUIApplication.isPad else {
            throw XCTSkip("the sidebar and its keyboard commands are the iPad's")
        }
        let app = XCUIApplication.openedDemo()
        app.expect(app.labelled("Inbox"), "the sidebar never appeared")

        app.typeKey("n", modifierFlags: .command)
        app.expect(app.navigationBars["New Message"], "⌘N in Inbox made no message")
        app.buttons["Close"].firstMatch.tap()

        app.typeKey("2", modifierFlags: .command)
        app.expect(app.navigationBars["Open Questions"], "⌘2 did not open the questions")

        app.typeKey("k", modifierFlags: .command)
        app.expect(app.navigationBars["Search"], "⌘K did not open Search")

        let project = app.labelled("PRJ · Purlay Mobile 2.4")
        app.expect(project, "the sidebar listed no project")
        app.revealInSidebar(project)
        project.tap()
        app.typeKey("n", modifierFlags: .command)
        app.expect(app.navigationBars["New Item"], "⌘N in a project made no item")
    }

}
