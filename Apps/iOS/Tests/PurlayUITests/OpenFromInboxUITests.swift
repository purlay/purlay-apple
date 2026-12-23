import XCTest

/// A message opened from Inbox shows its channel, on a phone and on an iPad. It runs on the demo workspace, so it needs no server.
@MainActor
final class OpenFromInboxUITests: XCTestCase {
    func testInboxRowOpensItsChannel() throws {
        let app = XCUIApplication()
        app.launchEnvironment = ["PURLAY_DEMO_PREVIEW": "1", "PURLAY_DEMO_SIGNED_IN": "1"]
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        // An iPad opens on Inbox, which its sidebar holds.
        let tab = app.tabBars.buttons["Inbox"].firstMatch
        if tab.waitForExistence(timeout: 15) { tab.tap() }
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Love the iOS 27 glass hierarchy")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "the demo's inbox has no such message")
        row.tap()

        let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 10), "the message's channel did not open")
    }
}
