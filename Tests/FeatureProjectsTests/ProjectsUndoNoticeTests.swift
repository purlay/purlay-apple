import Foundation
import Testing

@testable import FeatureProjects

@MainActor
@Suite("Undo word")
struct ProjectsUndoNoticeTests {
    /// A notice whose Undo counts its runs, so a test can say how often the way back ran.
    private final class Runs {
        var count = 0
    }

    private func notice(_ runs: Runs) -> ProjectsUndoNotice {
        ProjectsUndoNotice(message: "Moved", undo: { runs.count += 1 })
    }

    @Test("an Undo runs once, then the word is gone")
    func undoRunsOnce() {
        let runs = Runs()
        let shown = notice(runs)
        var current: ProjectsUndoNotice? = shown

        ProjectsUndoNoticeRule.use(&current, id: shown.id)?()
        let second = ProjectsUndoNoticeRule.use(&current, id: shown.id)

        #expect(current == nil)
        #expect(second == nil)
        #expect(runs.count == 1)
    }

    @Test("a tap that arrives after the word expired does nothing")
    func lateUndoAfterExpiryDoesNothing() {
        let runs = Runs()
        let shown = notice(runs)
        var current: ProjectsUndoNotice? = shown

        ProjectsUndoNoticeRule.end(&current, id: shown.id)
        ProjectsUndoNoticeRule.use(&current, id: shown.id)?()

        #expect(current == nil)
        #expect(runs.count == 0)
    }

    @Test("an older word's Undo or timer leaves the word shown now")
    func staleActsLeaveTheCurrentWord() {
        let olderRuns = Runs()
        let newerRuns = Runs()
        let older = notice(olderRuns)
        let newer = notice(newerRuns)
        var current: ProjectsUndoNotice? = newer

        let staleUndo = ProjectsUndoNoticeRule.use(&current, id: older.id)
        ProjectsUndoNoticeRule.end(&current, id: older.id)

        #expect(staleUndo == nil)
        #expect(current?.id == newer.id)
        #expect(olderRuns.count == 0)
        #expect(newerRuns.count == 0)
    }

    @Test("a word with nothing to undo is taken away without an Undo")
    func copiedWordHasNoUndo() {
        let shown = ProjectsUndoNotice(message: "Copied", undo: nil)
        var current: ProjectsUndoNotice? = shown

        let undo = ProjectsUndoNoticeRule.use(&current, id: shown.id)

        #expect(undo == nil)
        #expect(current == nil)
    }
}
