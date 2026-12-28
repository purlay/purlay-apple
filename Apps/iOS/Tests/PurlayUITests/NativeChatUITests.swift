import XCTest

@MainActor
final class NativeChatUITests: XCTestCase {
    func testJoinedChannelsLoadNativeHistoryAndRetryEarlierPage() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["PURLAY_CHAT_UITEST_SERVER"],
            let session = environment["PURLAY_CHAT_UITEST_SESSION"]
        else {
            throw XCTSkip("provide the chat history fixture and its local session")
        }

        let app = XCUIApplication()
        app.launchInEnglish(["PURLAY_DEV_SERVER": server, "PURLAY_DEV_RESET": "1", "PURLAY_DEV_SESSION": session])

        let general = app.descendants(matching: .any)["chat.channel.00000000-0000-4000-8000-000000000011"].firstMatch
        app.expect(general, within: Wait.launch, "the joined channel never appeared")
        XCTAssertTrue(general.debugDescription.contains("3 unread"))
        XCTAssertFalse(app.staticTexts["Unjoined Lobby"].exists)
        general.tap()

        let newest = app.staticTexts["Newest message"]
        let previous = app.staticTexts["Previous message"]
        app.expect(newest, "the latest page never opened")
        XCTAssertTrue(previous.exists)
        XCTAssertLessThan(previous.frame.minY, newest.frame.minY)

        let earlier = app.buttons["chat.loadEarlier"]
        XCTAssertTrue(earlier.exists)
        earlier.tap()
        app.expect(app.staticTexts["Couldn’t load earlier messages."], within: Wait.answer, "the refusal is not said")
        app.buttons["chat.loadEarlier"].tap()
        let oldest = app.staticTexts["Earlier history"]
        if !oldest.isHittable {
            app.scrollViews.firstMatch.swipeDown()
        }
        app.expect(oldest, within: Wait.answer, "the older page was not prepended")
        XCTAssertLessThan(oldest.frame.minY, previous.frame.minY)
        XCTAssertFalse(app.staticTexts["Couldn’t load earlier messages."].exists)
        capture("Channel history")

        if XCUIApplication.isPad,
            let original = environment["PURLAY_SHELL_UITEST_CHAT_WORKSPACE"],
            let other = environment["PURLAY_SHELL_UITEST_CORE_WORKSPACE"]
        {
            let switcher = app.buttons["workspace.switcher"]
            switcher.tap()
            app.buttons[other].firstMatch.tap()
            app.expect(app.staticTexts["No Modules Available"], "the other workspace did not open")
            XCTAssertFalse(newest.exists)
            switcher.tap()
            app.buttons[original].firstMatch.tap()
        } else {
            // The Back button: named after the root's title, which is the workspace's name, so it is found by its place.
            app.navigationBars.buttons.firstMatch.tap()
        }
        let quiet = app.descendants(matching: .any)["chat.channel.00000000-0000-4000-8000-000000000012"].firstMatch
        app.expect(quiet, "the list did not come back")
        quiet.tap()
        app.expect(app.staticTexts["Couldn’t Load Messages"], within: Wait.answer, "the refusal is not said")
        app.buttons["chat.retry"].tap()
        app.expect(app.staticTexts["No Messages Yet"], within: Wait.answer, "the retry brought nothing")
        XCTAssertFalse(newest.exists)
        capture("Empty history")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
