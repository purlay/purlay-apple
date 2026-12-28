import XCTest

/// New Project opens its form from the Projects page, on a phone and on an iPad. It runs on the demo workspace, so it needs no
/// server.
@MainActor
final class NewProjectUITests: XCTestCase {
    func testNewProjectOpensItsForm() throws {
        let app = XCUIApplication.openedDemo()

        let projects =
            XCUIApplication.isPad
            ? app.descendants(matching: .any)["Overview"].firstMatch : app.tabBars.buttons["Projects"].firstMatch
        app.expect(projects, "nothing leads to the projects")
        projects.tap()
        let button = app.buttons["New Project"].firstMatch
        app.expect(button, "the page has no New Project button")
        button.tap()

        let form = app.navigationBars["New Project"].firstMatch
        app.expect(form, "the form did not open")
        // Two presenters of one form closed it again at once.
        XCTAssertFalse(form.waitForNonExistence(timeout: Wait.absence), "the form closed by itself")
    }
}
