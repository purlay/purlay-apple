import PurlayContract
import PurlayKit
import PurlayWords
import SwiftUI

/// An item's two days, as the server holds them.
struct WorkItemDays: Hashable, Sendable {
    var startsOn: String?
    var dueOn: String?

    init(startsOn: String?, dueOn: String?) {
        self.startsOn = startsOn
        self.dueOn = dueOn
    }

    init(_ item: WorkItem) {
        self.init(startsOn: item.startsOn, dueOn: item.dueOn)
    }
}

/// A move of an item's days the server took, with the way back for exactly this move.
struct WorkItemDayMove {
    /// The item as the server answered.
    let item: WorkItem
    /// The days it had before.
    let before: WorkItemDays
    /// Puts `before` back, unless the item has been changed again since (D-406). Does nothing otherwise.
    let undo: @MainActor () -> Void
}

/// The one way the Timeline and the Calendar change an item's days (D-406, D-407, D-408, D-412): through the engine, which
/// shows the change at once and puts it back, saying why, when the server refuses it. The server also refuses a move of an
/// item someone else changed meanwhile. A move the server took is offered to the system's Undo (Cmd+Z) and handed back as a
/// `WorkItemDayMove`, whose own `undo` is what a banner calls, so a banner never undoes some other action on the stack.
@MainActor
final class WorkItemDayMover {
    private let model: AppModel
    private let projectID: Uuid
    private weak var undoManager: UndoManager?

    init(model: AppModel, projectID: Uuid, undoManager: UndoManager?) {
        self.model = model
        self.projectID = projectID
        self.undoManager = undoManager
    }

    /// The item as the engine has it now: the optimistic copy and the revert are made from what is read here, never a stale one.
    func current(_ id: Uuid) -> WorkItem? {
        model.workItemsByProject[projectID]?.first { $0.id == id }
    }

    /// Gives the item `days`; nil when nothing changed or the server refused.
    func move(_ id: Uuid, to days: WorkItemDays) async -> WorkItemDayMove? {
        guard let item = current(id) else { return nil }
        let before = WorkItemDays(item)
        guard days != before, let saved = await send(item, from: before, to: days) else { return nil }
        let entry = WorkItemDayUndo(
            undoManager: undoManager, actionName: String(localized: ProjectsWords.timelineChangeDates),
            revert: { [self] from, to in revert(id, expected: from, restore: to) })
        entry.register(done: days, before: before)
        return WorkItemDayMove(item: saved, before: before, undo: { entry.undoFromBanner(done: days, before: before) })
    }

    private func send(_ item: WorkItem, from before: WorkItemDays, to days: WorkItemDays) async -> WorkItem? {
        // `nil` leaves a day as it is; `.some(nil)` would clear it, which a move never does to a day the item has.
        await model.updateWorkItem(
            item,
            startsOn: days.startsOn == before.startsOn ? nil : .some(days.startsOn),
            dueOn: days.dueOn == before.dueOn ? nil : .some(days.dueOn),
            expectedUpdatedAt: item.updatedAt)
    }

    /// Gives back `restore` when the item still has the days `expected`; false, and nothing sent, when it was changed since.
    private func revert(_ id: Uuid, expected: WorkItemDays, restore: WorkItemDays) -> Bool {
        guard let item = current(id), WorkItemDays(item) == expected else { return false }
        Task { _ = await send(item, from: expected, to: restore) }
        return true
    }
}

/// One move's way back, offered twice: on the system's Undo stack (⌘Z, and Redo after it) and by the page's banner. Whichever
/// is used first is the only one: the banner's Undo takes the move's entry off the system's stack, so ⌘Z never finds a dead
/// entry later. The entry is the stack's target, one per move, so removing it leaves every other action where it was.
@MainActor
final class WorkItemDayUndo {
    /// Puts back the days `from` → `to`; false when the item no longer has `from` and nothing was done.
    typealias Revert = @MainActor (_ from: WorkItemDays, _ to: WorkItemDays) -> Bool

    private weak var undoManager: UndoManager?
    private let actionName: String
    private let revert: Revert

    init(undoManager: UndoManager?, actionName: String, revert: @escaping Revert) {
        self.undoManager = undoManager
        self.actionName = actionName
        self.revert = revert
    }

    /// Offers the step from `done` back to `before` to the system's Undo.
    func register(done: WorkItemDays, before: WorkItemDays) {
        guard let undoManager else { return }
        // The handler holds the entry: the undo manager does not keep its target alive, and ⌘Z must work after the banner
        // is gone.
        undoManager.registerUndo(withTarget: self) { [self] _ in
            MainActor.assumeIsolated {
                // Registered while undoing, so it lands on the redo stack as the system expects.
                if revert(done, before) { register(done: before, before: done) }
            }
        }
        undoManager.setActionName(actionName)
    }

    /// The banner's Undo: the same step, and this move's entries taken off the system's stack once it is done.
    func undoFromBanner(done: WorkItemDays, before: WorkItemDays) {
        guard revert(done, before) else { return }
        undoManager?.removeAllActions(withTarget: self)
    }
}
