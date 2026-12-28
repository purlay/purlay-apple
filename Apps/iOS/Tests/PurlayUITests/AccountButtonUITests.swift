import XCTest

/// The account opens from its button on a phone and on an iPad. On an iPad the button is at the sidebar's foot, where the system
/// kept a plain-style button from VoiceOver, Switch Control and tests. It runs on the demo workspace, so it needs no server.
@MainActor
final class AccountButtonUITests: XCTestCase {
    func testTheAccountOpensFromItsButton() throws {
        let app = XCUIApplication.openedDemo()

        let account = app.buttons["account.menu"].firstMatch
        app.expect(account, "nothing that reads the screen can reach the account")
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "account-button"
        screen.lifetime = .keepAlways
        add(screen)
        account.tap()
        app.expect(app.navigationBars["Account"].firstMatch, "the account did not open")
    }
}
