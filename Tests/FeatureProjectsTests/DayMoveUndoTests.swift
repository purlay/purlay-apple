import Foundation
import Testing

@testable import FeatureProjects

/// A day move's way back is offered by the system's Undo and by the page's banner, and only one of them is ever live.
@MainActor
@Suite("Day move undo")
struct DayMoveUndoTests {
    private let before = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-16")
    private let done = WorkItemDays(startsOn: "2026-12-15", dueOn: "2026-12-17")

    /// An undo manager whose actions are grouped by hand, as a test has no event loop to group them.
    private func manager() -> UndoManager {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }

    private func registered(
        on manager: UndoManager, applies: @escaping () -> Bool = { true }
    ) -> (WorkItemDayUndo, () -> [WorkItemDays]) {
        final class Log {
            var steps: [WorkItemDays] = []
        }
        let log = Log()
        let entry = WorkItemDayUndo(undoManager: manager, actionName: "Change Dates") { _, to in
            guard applies() else { return false }
            log.steps.append(to)
            return true
        }
        manager.beginUndoGrouping()
        entry.register(done: done, before: before)
        manager.endUndoGrouping()
        return (entry, { log.steps })
    }

    @Test("the banner's Undo puts the days back and leaves no dead entry for Cmd+Z")
    func bannerRemovesSystemEntry() {
        let manager = manager()
        let (entry, steps) = registered(on: manager)
        #expect(manager.canUndo)

        entry.undoFromBanner(done: done, before: before)
        #expect(steps() == [before])
        #expect(!manager.canUndo)
    }

    @Test("Cmd+Z still undoes once the banner is gone, and Redo moves the days again")
    func systemUndoAndRedo() {
        let manager = manager()
        // Only the stack holds the entry now, as once the banner has timed out.
        let steps = registered(on: manager).1

        manager.undo()
        #expect(steps() == [before])
        #expect(manager.canRedo)
        manager.redo()
        #expect(steps() == [before, done])
        #expect(manager.canUndo)
    }

    @Test("the banner's Undo of an item changed since does nothing and keeps the other actions on the stack")
    func bannerOfChangedItemKeepsStack() {
        let manager = manager()
        final class Other {}
        let other = Other()
        manager.beginUndoGrouping()
        manager.registerUndo(withTarget: other) { _ in }
        manager.endUndoGrouping()
        let (entry, steps) = registered(on: manager, applies: { false })

        entry.undoFromBanner(done: done, before: before)
        #expect(steps().isEmpty)
        #expect(manager.canUndo)
        manager.undo()
        #expect(manager.canUndo)
    }

    @Test("the banner's Undo removes only its own move from the stack")
    func bannerKeepsOtherMoves() {
        let manager = manager()
        let (_, firstSteps) = registered(on: manager)
        let (second, _) = registered(on: manager)

        second.undoFromBanner(done: done, before: before)
        #expect(manager.canUndo)
        manager.undo()
        #expect(firstSteps() == [before])
    }
}
