import XCTest

/// A message opened from Inbox shows its channel, on a phone and on an iPad. It runs on the demo workspace, so it needs no server.
@MainActor
final class OpenFromInboxUITests: XCTestCase {
    func testInboxRowOpensItsChannel() throws {
        let app = XCUIApplication.openedDemo()

        // An iPad opens on Inbox, which its sidebar holds.
        if !XCUIApplication.isPad {
            let tab = app.tabBars.buttons["Inbox"].firstMatch
            app.expect(tab, "there is no Inbox tab")
            tab.tap()
        }
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Love the iOS 27 glass hierarchy")
        ).firstMatch
        app.expect(row, "the demo's inbox has no such message")
        row.tap()

        let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
        app.expect(composer, "the message's channel did not open")
    }
}
