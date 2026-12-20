import CoreGraphics
import Testing

@testable import FeatureProjects

@Suite("A project's name goes to the navigation bar once it has scrolled under the bars")
struct ScrolledTitleTests {
    @Test("at rest the name is on the page, not in the bar")
    func atRest() {
        #expect(!ScrolledTitle.showsInBar(visibleTop: 0, titleBottom: 52))
    }

    @Test("while part of the name still shows on the page, the bar stays empty")
    func partlyUnder() {
        #expect(!ScrolledTitle.showsInBar(visibleTop: 40, titleBottom: 52))
    }

    @Test("once the whole name is under the bars, the bar shows it")
    func fullyUnder() {
        #expect(ScrolledTitle.showsInBar(visibleTop: 52, titleBottom: 52))
        #expect(ScrolledTitle.showsInBar(visibleTop: 900, titleBottom: 52))
    }

    @Test("before the name is measured the bar shows nothing")
    func unmeasured() {
        #expect(!ScrolledTitle.showsInBar(visibleTop: 300, titleBottom: 0))
    }
}
