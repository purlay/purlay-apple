import XCTest

/// What the iPad's keyboard-command tests ask of the sidebar, in one place.
@MainActor
extension XCUIApplication {
    /// The first element of any type whose accessibility label is exactly this.
    func labelled(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Scrolls the sidebar until the element can be tapped: in a window shorter than the screen (iPadOS's windowed
    /// apps) the projects sit below the sidebar's fold. Gives up after a few swipes, leaving the tap to fail visibly.
    func revealInSidebar(_ element: XCUIElement) {
        // `isHittable` reads the screen, not the window: a row under a short window's edge still counts as hittable,
        // and a tap there lands on whatever covers it. The window's frame is the edge that matters.
        let window = windows.firstMatch.frame
        let start = labelled("Saved").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for _ in 0..<4 where !window.contains(element.frame) {
            // A slow drag scrolls the list; a swipe on a row is read as the row's own gesture.
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -240)))
        }
    }
}
