import XCTest

/// Reporting and blocking, by hand, in the demo's workspace: what App Review asks of an app where people write to each other.
@MainActor
final class ModerationUITests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app = .openedDemo()
    }

    private var isPad: Bool { XCUIApplication.isPad }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Scrolls what is on top. A phone's menu is in the upper half even when large text leaves it a few rows high; the iPad's
    /// opens beside the message, over the sidebar.
    private func scrollOn(menu: Bool) {
        let window = app.windows.firstMatch
        let (x, from, to) = menu && isPad ? (0.22, 0.8, 0.45) : (0.4, 0.42, 0.14)
        window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: from))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: to)))
    }

    /// Taps what a person would scroll to: a long menu and a long form hold it back until then.
    private func tap(
        _ identifier: String, inMenu: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        let found = element(identifier)
        if !(found.exists || found.waitForExistence(timeout: Wait.absence)) || !found.isHittable {
            for _ in 0..<8 {
                if found.exists && found.isHittable { break }
                scrollOn(menu: inMenu)
            }
        }
        app.expect(found, "no \(identifier)", file: file, line: line)
        found.tap()
    }

    private func message(_ words: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    func testReportAMessageThenBlockItsAuthorAndUnblock() {
        app.openConversation("engineering")
        let words = message("Should we gate")
        app.expect(words, "the channel does not show the message")
        words.press(forDuration: 1.2)
        tap("chat.message.report", inMenu: true)
        app.expect(element("report.reason.spam"), "the report form did not open")
        tap("report.reason.harassment")
        tap("report.send")
        app.expect(element("report.thenBlock"), within: Wait.answer, "the report was not sent")
        tap("report.thenBlock")
        app.expect(element("block.confirm"), "blocking does not ask")
        tap("block.confirm")
        app.expect(element("chat.unblock"), within: Wait.answer, "nothing stands for the hidden messages")
        // The newest one: the others are above, out of sight.
        app.descendants(matching: .any).matching(identifier: "chat.unblock").allElementsBoundByIndex
            .last { $0.isHittable }?.tap()
        app.expect(message("Should we gate"), within: Wait.answer, "the words did not come back")
    }

    func testAForbiddenWordIsSaidAtTheMessageAndItsWordsComeBack() {
        app.openConversation("engineering")
        let box = element("chat.composer")
        app.expect(box, "the channel has no message box")
        box.tap()
        box.typeText("That darn test")
        tap("chat.send")
        app.expect(element("chat.outbox.edit"), within: Wait.answer, "the refusal offers no edit")
        tap("chat.outbox.edit")
        XCTAssertFalse(element("chat.outbox.edit").waitForExistence(timeout: Wait.absence))
        XCTAssertEqual(box.value as? String, "That darn test")
    }

    func testAClosedDirectMessageSaysSoAndTheListLiftsTheBlock() {
        app.openConversation("Kerem Aydın")
        app.expect(element("chat.composer.blocked"), "the message box still shows")
        XCTAssertFalse(element("chat.composer").exists)
    }

    func testBlockedPeopleInTheAccount() {
        tap("account.menu")
        tap("account.blockedPeople")
        app.expect(element("account.unblock.kerem"), "the list has no Kerem")
        tap("account.unblock.kerem")
        XCTAssertTrue(element("account.unblock.kerem").waitForNonExistence(timeout: Wait.answer), "the block stays")
    }

    func testAPersonsCardReportsAndBlocks() {
        app.openConversation("engineering")
        app.expect(message("Should we gate"), "the channel does not show the message")
        // The picture, as the note to App Review says it. The feed may still be settling at its end, so it is tried again.
        let faces = app.buttons.matching(NSPredicate(format: "label == 'Mert Demir'"))
        for _ in 0..<3 where !element("person.report").exists {
            let face = faces.allElementsBoundByIndex.last { $0.isHittable && $0.frame.width < 50 }
            face?.tap()
            _ = element("person.report").waitForExistence(timeout: Wait.absence)
        }
        app.expect(element("person.report"), "the card did not open")
        tap("person.block")
        tap("block.confirm")
        app.expect(element("person.unblock"), within: Wait.answer, "the person is not blocked")
        tap("person.unblock")
        app.expect(element("person.block"), within: Wait.answer, "the block stays")
    }

    func testReportsWaitInTheInbox() {
        app.labelled("Inbox").tap()
        app.expect(element("inbox.report"), "no report waits in Inbox")
    }

    func testAnUnsentMessageIsDeletedAfterAsking() {
        app.openConversation("engineering")
        let box = element("chat.composer")
        app.expect(box, "the channel has no message box")
        box.tap()
        box.typeText("That darn test")
        tap("chat.send")
        app.expect(element("chat.outbox.delete"), within: Wait.answer, "the refusal offers no delete")
        tap("chat.outbox.delete")
        app.expect(element("chat.outbox.delete.confirm"), "it was not asked first")
        tap("chat.outbox.delete.confirm")
        XCTAssertTrue(
            element("chat.outbox.delete").waitForNonExistence(timeout: Wait.screen), "the message is still there")
    }
}
