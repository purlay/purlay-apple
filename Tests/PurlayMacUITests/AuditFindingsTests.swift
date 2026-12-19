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

    @Test("the window is never narrower than its sidebar, conversation and inspector at their narrowest")
    func windowMinimum() {
        #expect(
            WindowLayout.minimumWidth
                >= WindowLayout.sidebarMinimum + WindowLayout.detailMinimum + WindowLayout.inspectorMinimum)
    }
}
