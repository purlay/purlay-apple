import CoreGraphics
import Testing

@testable import FeatureProjects

@Suite("Timeline on a phone")
struct TimelinePhoneLayoutTests {
    // MARK: Outline column

    @Test("a phone's outline takes two fifths of the width, so the chart has the larger share")
    func phoneOutlineShare() {
        let width = TimelineOutline.width(base: 192, isCompact: true, availableWidth: 351, isAccessibilitySize: false)
        #expect(abs(width - 140.4) < 0.01)
    }

    @Test("a phone's outline never passes its token, and a wide screen keeps the token's width")
    func outlineKeepsTokens() {
        #expect(
            TimelineOutline.width(base: 192, isCompact: true, availableWidth: 580, isAccessibilitySize: false) == 192)
        #expect(
            TimelineOutline.width(base: 300, isCompact: false, availableWidth: 700, isAccessibilitySize: false) == 300)
    }

    @Test("an accessibility text size widens the outline, up to half of the width")
    func outlineGrowsForAccessibility() {
        let phone = TimelineOutline.width(base: 192, isCompact: true, availableWidth: 351, isAccessibilitySize: true)
        #expect(phone == 175.5)
        let wide = TimelineOutline.width(base: 300, isCompact: false, availableWidth: 700, isAccessibilitySize: true)
        #expect(wide == 350)
    }

    @Test("an unknown width leaves the token as it is")
    func outlineWithoutWidth() {
        #expect(TimelineOutline.width(base: 192, isCompact: true, availableWidth: 0, isAccessibilitySize: true) == 192)
    }

    // MARK: Scale labels

    @Test("a label inside its stretch and the viewport stays where it starts")
    func labelInside() {
        let x = TimelineScale.labelX(
            start: 100, span: 80, labelWidth: 40, viewport: 400, inset: 6, centered: false)
        #expect(x == 106)
    }

    @Test("a label whose stretch began before the viewport slides in from the edge while the stretch has room")
    func labelSlides() {
        let x = TimelineScale.labelX(start: -20, span: 80, labelWidth: 40, viewport: 400, inset: 6, centered: false)
        #expect(x == 6)
    }

    @Test("a label that would be cut at the leading edge is left out, so no half-word shows")
    func labelCutAtLeadingEdge() {
        #expect(
            TimelineScale.labelX(start: -60, span: 80, labelWidth: 40, viewport: 400, inset: 6, centered: false) == nil)
    }

    @Test("a label that would be cut at the trailing edge is left out")
    func labelCutAtTrailingEdge() {
        #expect(
            TimelineScale.labelX(start: 380, span: 80, labelWidth: 40, viewport: 400, inset: 6, centered: false) == nil)
    }

    @Test("a day's centred label is left out when its day is cut by either edge")
    func centredLabelCut() {
        #expect(
            TimelineScale.labelX(start: -20, span: 48, labelWidth: 20, viewport: 400, inset: 6, centered: true) == nil)
        #expect(
            TimelineScale.labelX(start: 100, span: 48, labelWidth: 20, viewport: 400, inset: 6, centered: true) == 114)
    }

    @Test("a label wider than its stretch is left out")
    func labelTooWide() {
        #expect(
            TimelineScale.labelX(start: 0, span: 30, labelWidth: 40, viewport: 400, inset: 6, centered: false) == nil)
    }

    // MARK: Rows in sight

    @Test("the part of the rows the page shows, with a margin")
    func rowsInSight() {
        // Rows 2000 high, their top 500 above the page's top; the page is 800 high.
        let sight = TimelineRowsWindow.inSight(
            rows: CGRect(x: 0, y: -500, width: 300, height: 2000), page: 800, margin: 100)
        #expect(sight == 400...1400)
    }

    @Test("rows below the page's top start at zero and stop short of the page's foot")
    func rowsBelowPageTop() {
        let sight = TimelineRowsWindow.inSight(
            rows: CGRect(x: 0, y: 300, width: 300, height: 2000), page: 800, margin: 100)
        #expect(sight == 0...600)
    }

    @Test("rows scrolled out of the page leave an empty window at their edge")
    func rowsOutOfSight() {
        let above = TimelineRowsWindow.inSight(
            rows: CGRect(x: 0, y: -5000, width: 300, height: 2000), page: 800, margin: 100)
        #expect(above.lowerBound == 2000 && above.upperBound == 2000)
        let below = TimelineRowsWindow.inSight(
            rows: CGRect(x: 0, y: 2000, width: 300, height: 2000), page: 800, margin: 100)
        #expect(below.lowerBound == 0 && below.upperBound == 0)
    }
}
