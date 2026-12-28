import XCTest

/// How the UI tests find and open what the sidebar (the phone's list) holds, in one place.
@MainActor
extension XCUIApplication {
    /// The first element of any type whose accessibility label is exactly this.
    func labelled(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Scrolls the sidebar until the element can be tapped. The sidebar makes a row only once it is scrolled to, and in a window
    /// shorter than the screen (iPadOS's windowed apps) most of it is below the fold. Gives up after a while, leaving the tap to
    /// fail visibly.
    func revealInSidebar(_ element: XCUIElement) {
        // `isHittable` reads the screen, not the window: a row under a short window's edge still counts as hittable, and a tap
        // there lands on whatever covers it. The window's frame, less the sidebar's foot, is the edge that matters.
        let window = windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.7))
        let foot = window.frame.maxY - 90
        // Asked once: the sidebar may draw the row anew between "is it there" and "where is it", and the second then fails the test.
        func isAboveTheFoot() -> Bool { (try? element.snapshot()).map { $0.frame.maxY < foot } ?? false }
        for _ in 0..<14 where !isAboveTheFoot() {
            // A slow drag scrolls the list; a swipe on a row is read as the row's own gesture.
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -240)))
        }
    }

    /// Opens a channel or a direct message by what its row says, from the iPad's sidebar or the phone's list. The place that
    /// lists it is on the screen already.
    func openConversation(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'chat.channel.' AND label CONTAINS %@", title))
            .firstMatch
        if UIDevice.current.userInterfaceIdiom == .pad {
            revealInSidebar(row)
        } else {
            for _ in 0..<14 where !(row.exists && row.isHittable) { swipeUp() }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no row for \(title)", file: file, line: line)
        row.tap()
    }
}
