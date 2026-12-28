import XCTest

@MainActor
final class NativeComposerUITests: XCTestCase {
    func testSendEchoRetryAndWorkspaceScope() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["PURLAY_COMPOSER_UITEST_SERVER"],
            let session = environment["PURLAY_COMPOSER_UITEST_SESSION"],
            let origin = URL(string: server)
        else { throw XCTSkip("provide the local composer fixture and its session") }

        continueAfterFailure = false
        let regular = XCUIApplication.isPad
        let app = XCUIApplication()
        app.launchInEnglish(["PURLAY_DEV_SERVER": server, "PURLAY_DEV_RESET": "1", "PURLAY_DEV_SESSION": session])

        let general = app.descendants(matching: .any)["chat.channel.00000000-0000-4000-8000-000000000011"].firstMatch
        app.expect(general, within: Wait.launch, "the joined channel never appeared")
        general.tap()
        let field = app.descendants(matching: .any)["chat.composer"].firstMatch
        let send = app.buttons["chat.send"]
        app.expect(field, "the channel has no message box")
        XCTAssertFalse(send.isEnabled)
        XCTAssertEqual(send.label, "Send Message")
        field.tap()
        field.typeText("   ")
        XCTAssertFalse(send.isEnabled, "space-only drafts must stay unsent")
        field.typeText("Hello from iOS")
        XCTAssertTrue(send.isEnabled)
        send.doubleTap()

        app.expect(app.staticTexts["Hello from iOS"], "the message is not in the feed")
        let initialAttempts = try await sends(at: origin)
        let first = try XCTUnwrap(initialAttempts.first)
        XCTAssertEqual(initialAttempts.count, 1)
        let pending = app.descendants(matching: .any)["chat.pending.\(first.id)"].firstMatch
        let echo = app.descendants(matching: .any).matching(identifier: "chat.message.\(first.id)")
        XCTAssertTrue(pending.staticTexts["Hello from iOS"].exists, "the local row should appear before the echo")
        XCTAssertFalse(echo.firstMatch.exists)
        capture("Optimistic message")
        var release = URLRequest(url: origin.appending(path: "composer-echo"))
        release.httpMethod = "POST"
        let (_, response) = try await URLSession.shared.data(for: release)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 204)
        app.expect(echo.firstMatch, within: Wait.answer, "the echo never came")
        XCTAssertTrue(echo.firstMatch.staticTexts["Hello from iOS"].exists)
        XCTAssertEqual(echo.count, 1)
        XCTAssertFalse(pending.exists)
        XCTAssertFalse(send.isEnabled)

        field.tap()
        field.typeText("Try this again")
        send.tap()
        let retry = app.buttons["chat.outbox.retry"].firstMatch
        app.expect(retry, within: Wait.answer, "the refusal offers no retry")
        XCTAssertTrue(app.staticTexts["Couldn’t send message."].exists)
        capture("Failed message")
        field.tap()
        field.typeText("Scoped draft")

        let switcher = app.buttons["workspace.switcher"]
        if !regular { app.navigationBars.buttons["Chat"].firstMatch.tap() }
        switcher.tap()
        app.buttons["Beacon Research"].firstMatch.tap()
        app.expect(app.staticTexts["No Modules Available"], "the other workspace did not open")
        XCTAssertFalse(field.exists)
        XCTAssertFalse(retry.exists)
        switcher.tap()
        app.buttons["Alpha Studio"].firstMatch.tap()
        app.expect(general, "the first workspace did not come back")
        general.tap()
        app.expect(field, "the channel did not open again")
        XCTAssertEqual(field.value as? String, "Scoped draft")
        app.expect(retry, "the scoped outbox should reappear only in its own channel")
        retry.tap()
        let secondAttempts = try await sends(at: origin)
        let failed = try XCTUnwrap(secondAttempts.dropFirst().first)
        let recovered = app.descendants(matching: .any).matching(identifier: "chat.message.\(failed.id)")
        app.expect(recovered.firstMatch, within: Wait.answer, "the retry never arrived")
        XCTAssertTrue(recovered.firstMatch.staticTexts["Try this again"].exists)
        XCTAssertEqual(recovered.count, 1)
        XCTAssertFalse(retry.exists)
        capture("Reconciled messages")

        app.navigationBars.buttons["Chat"].firstMatch.tap()
        let announcements = app.descendants(matching: .any)["chat.channel.00000000-0000-4000-8000-000000000014"]
            .firstMatch
        app.expect(announcements, "the list did not come back")
        announcements.tap()
        app.expect(
            app.staticTexts["Only workspace owners and admins can post here."], "the channel does not say who may post")
        XCTAssertFalse(field.exists)
        XCTAssertFalse(send.exists)

        let attempts = try await sends(at: origin)
        XCTAssertEqual(attempts.map(\.content), ["Hello from iOS", "Try this again", "Try this again"])
        XCTAssertEqual(attempts.map(\.channel), Array(repeating: "00000000-0000-4000-8000-000000000011", count: 3))
        XCTAssertEqual(attempts.dropFirst().first?.id, attempts.last?.id, "retry must reuse the original message ID")
    }

    private func sends(at origin: URL) async throws -> [Attempt] {
        let (data, response) = try await URLSession.shared.data(from: origin.appending(path: "composer-proof"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        return try JSONDecoder().decode([Attempt].self, from: data)
    }

    private struct Attempt: Decodable {
        let id: String
        let content: String
        let channel: String
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
