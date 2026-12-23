import XCTest

/// Reporting and blocking, by hand, in the demo's workspace: what App Review asks of an app where people write to each other.
@MainActor
final class ModerationUITests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchEnvironment["PURLAY_DEMO_SIGNED_IN"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // The iPad's sidebar stands beside the page it opens.
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        let ready = isPad ? "workspace.switcher" : "account.menu"
        XCTAssertTrue(element(ready).waitForExistence(timeout: 20), "the demo never opened")
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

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
        if !found.waitForExistence(timeout: 3) || !found.isHittable {
            for _ in 0..<8 where !(found.exists && found.isHittable) { scrollOn(menu: inMenu) }
        }
        XCTAssertTrue(found.exists, "no \(identifier)", file: file, line: line)
        found.tap()
    }

    /// Opens a channel or a direct message by what its row says.
    private func open(_ title: String) {
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'chat.channel.' AND label CONTAINS %@", title))
            .firstMatch
        if isPad {
            // The sidebar makes a row only once it is scrolled to, and its foot covers the last of the window.
            let window = app.windows.firstMatch
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.7))
            for _ in 0..<14 where !(row.exists && row.frame.maxY < window.frame.maxY - 90) {
                start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -240)))
            }
            XCTAssertTrue(row.exists, "the sidebar lists no \(title)")
            return row.tap()
        }
        for _ in 0..<14 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no row for \(title)")
        row.tap()
    }

    private func message(_ words: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    func testReportAMessageThenBlockItsAuthorAndUnblock() {
        open("engineering")
        let words = message("Should we gate")
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.press(forDuration: 1.2)
        tap("chat.message.report", inMenu: true)
        XCTAssertTrue(element("report.reason.spam").waitForExistence(timeout: 5))
        tap("report.reason.harassment")
        tap("report.send")
        XCTAssertTrue(element("report.thenBlock").waitForExistence(timeout: 5), "the report was not sent")
        tap("report.thenBlock")
        XCTAssertTrue(element("block.confirm").waitForExistence(timeout: 5))
        tap("block.confirm")
        XCTAssertTrue(element("chat.unblock").waitForExistence(timeout: 5), "nothing stands for the hidden messages")
        // The newest one: the others are above, out of sight.
        app.descendants(matching: .any).matching(identifier: "chat.unblock").allElementsBoundByIndex
            .last { $0.isHittable }?.tap()
        XCTAssertTrue(message("Should we gate").waitForExistence(timeout: 10), "the words did not come back")
    }

    func testAForbiddenWordIsSaidAtTheMessageAndItsWordsComeBack() {
        open("engineering")
        let box = element("chat.composer")
        XCTAssertTrue(box.waitForExistence(timeout: 10))
        box.tap()
        box.typeText("That darn test")
        tap("chat.send")
        XCTAssertTrue(element("chat.outbox.edit").waitForExistence(timeout: 10), "the refusal offers no edit")
        tap("chat.outbox.edit")
        XCTAssertFalse(element("chat.outbox.edit").waitForExistence(timeout: 1))
        XCTAssertEqual(box.value as? String, "That darn test")
    }

    func testAClosedDirectMessageSaysSoAndTheListLiftsTheBlock() {
        open("Kerem Aydın")
        XCTAssertTrue(element("chat.composer.blocked").waitForExistence(timeout: 10), "the message box still shows")
        XCTAssertFalse(element("chat.composer").exists)
    }

    func testBlockedPeopleInTheAccount() {
        if isPad {
            // The system leaves the sidebar's bottom bar out of what a test can ask for, so its button is found by its place.
            let window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 1)).withOffset(CGVector(dx: 134, dy: -50)).tap()
        } else {
            tap("account.menu")
        }
        tap("account.blockedPeople")
        XCTAssertTrue(element("account.unblock.kerem").waitForExistence(timeout: 5))
        tap("account.unblock.kerem")
        XCTAssertTrue(element("account.unblock.kerem").waitForNonExistence(timeout: 5))
    }

    func testAPersonsCardReportsAndBlocks() {
        open("engineering")
        XCTAssertTrue(message("Should we gate").waitForExistence(timeout: 10))
        // The picture, as the note to App Review says it. The feed may still be settling at its end, so it is tried again.
        let faces = app.buttons.matching(NSPredicate(format: "label == 'Mert Demir'"))
        for _ in 0..<3 where !element("person.report").exists {
            let face = faces.allElementsBoundByIndex.last { $0.isHittable && $0.frame.width < 50 }
            face?.tap()
            _ = element("person.report").waitForExistence(timeout: 3)
        }
        XCTAssertTrue(element("person.report").waitForExistence(timeout: 5))
        tap("person.block")
        tap("block.confirm")
        XCTAssertTrue(element("person.unblock").waitForExistence(timeout: 5))
        tap("person.unblock")
        XCTAssertTrue(element("person.block").waitForExistence(timeout: 5))
    }

    func testReportsWaitInTheInbox() {
        app.labelled("Inbox").tap()
        XCTAssertTrue(element("inbox.report").waitForExistence(timeout: 10))
    }
}
