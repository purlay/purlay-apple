import XCTest

/// New Project opens its form from the Projects page, on a phone and on an iPad. It runs on the demo workspace, so it needs no
/// server.
@MainActor
final class NewProjectUITests: XCTestCase {
    func testNewProjectOpensItsForm() throws {
        let app = XCUIApplication()
        app.launchEnvironment = ["PURLAY_DEMO_PREVIEW": "1", "PURLAY_DEMO_SIGNED_IN": "1"]
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let tab = app.tabBars.buttons["Projects"].firstMatch
        if tab.waitForExistence(timeout: 15) {
            tab.tap()
        } else {
            app.descendants(matching: .any)["Overview"].firstMatch.tap()
        }
        let button = app.buttons["New Project"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the page has no New Project button")
        button.tap()

        let form = app.navigationBars["New Project"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5), "the form did not open")
        // Two presenters of one form closed it again at once.
        XCTAssertFalse(form.waitForNonExistence(timeout: 3), "the form closed by itself")
    }
}
