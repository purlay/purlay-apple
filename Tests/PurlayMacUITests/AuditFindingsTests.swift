import Foundation
import PurlayTokens
import Testing

@testable import PurlayMacUI

/// What the macOS audit changed in the feature views (from purlay-macos `feat/macos-27-audit-and-parity`).
@MainActor
@Suite("the macOS audit's findings")
struct AuditFindingsTests {
    @Test("the Deep Work bar is drawn again every half minute and at the end itself, and not after it")
    func deepWorkBarSchedule() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(75)
        let entries = Array(DeepWorkBarSchedule(end: end).entries(from: start, mode: .normal))
        #expect(entries == [start, start.addingTimeInterval(30), start.addingTimeInterval(60), end])

        let past = Array(DeepWorkBarSchedule(end: start).entries(from: end, mode: .normal))
        #expect(past == [end])
    }

    @Test("the message box grows to a quarter of the height it has, two lines at the least and twelve at the most")
    func composerRows() {
        let line = Typography.body.lineHeightPoints
        #expect(ComposerRows.limit(forHeight: 0) == ComposerRows.most)
        #expect(ComposerRows.limit(forHeight: line * 4 * 6 + 1) == 6)
        #expect(ComposerRows.limit(forHeight: line * 2) == ComposerRows.least)
        #expect(ComposerRows.limit(forHeight: line * 4 * 40) == ComposerRows.most)
    }

    @Test("the window is never narrower than the conversation and the widest inspector")
    func windowMinimum() {
        #expect(WindowLayout.minimumWidth >= WindowLayout.detailMinimum + WindowLayout.inspectorMaximum)
    }

    @Test(
        "the sidebar folds while an inspector has no room beside it, and comes back when it has, or the inspector closes"
    )
    func sidebarFold() {
        let narrow = WindowLayout.Widths(window: 948, sidebar: 280, inspector: 380)
        #expect(WindowLayout.Fold(widths: narrow, inspector: true).foldsSidebar)
        #expect(!WindowLayout.Fold(widths: narrow, inspector: false).foldsSidebar)
        #expect(WindowLayout.Fold(widths: narrow, inspector: false).unfolds)
        #expect(!WindowLayout.Fold(widths: narrow, inspector: true).unfolds)
        let wide = WindowLayout.Widths(window: 1_100, sidebar: 280, inspector: 380)
        #expect(!WindowLayout.Fold(widths: wide, inspector: true).foldsSidebar)
        #expect(WindowLayout.Fold(widths: wide, inspector: true).unfolds)
        let squeezed = WindowLayout.Widths(window: 948, sidebar: 280, inspector: 270)
        #expect(WindowLayout.Fold(widths: squeezed, inspector: true).foldsSidebar)
        let unmeasured = WindowLayout.Widths(window: 0, sidebar: 280, inspector: 380)
        #expect(!WindowLayout.Fold(widths: unmeasured, inspector: true).foldsSidebar)
    }
}
