import Foundation
import PurlayContract
import PurlayKit
import PurlayWords

/// Writes a Timeline move or resize through the engine and offers it to the system's Undo (D-407, D-408, D-412). The engine
/// shows the change at once, puts it back and says why when the server refuses it, so a refused move leaves no Undo behind.
@MainActor
final class TimelineDateWriter {
    private let model: AppModel
    private let projectID: Uuid
    private weak var undoManager: UndoManager?

    init(model: AppModel, projectID: Uuid, undoManager: UndoManager?) {
        self.model = model
        self.projectID = projectID
        self.undoManager = undoManager
    }

    /// The item as the engine has it now: the optimistic copy and the revert are made from what is passed, never a stale one.
    func current(_ id: Uuid) -> WorkItem? {
        model.workItemsByProject[projectID]?.first { $0.id == id }
    }

    /// Writes `dates`; on success registers the way back and returns the days it had before.
    func change(_ id: Uuid, to dates: TimelineDates) async -> TimelineDates? {
        guard let item = current(id) else { return nil }
        let previous = TimelineDates(startsOn: item.startsOn, dueOn: item.dueOn)
        guard previous != dates, await write(item, to: dates) else { return nil }
        registerUndo(id, back: previous, forward: dates)
        return previous
    }

    private func write(_ item: WorkItem, to dates: TimelineDates) async -> Bool {
        // `nil` leaves a day as it is; `.some(nil)` would clear it, which a move never does to a day the item has.
        let startsOn: String?? = dates.startsOn == item.startsOn ? nil : .some(dates.startsOn)
        let dueOn: String?? = dates.dueOn == item.dueOn ? nil : .some(dates.dueOn)
        guard startsOn != nil || dueOn != nil else { return false }
        return await model.updateWorkItem(item, startsOn: startsOn, dueOn: dueOn) != nil
    }

    /// Registers going back to `back`; undoing it registers the redo the same way, inside the undo, as the system expects.
    private func registerUndo(_ id: Uuid, back: TimelineDates, forward: TimelineDates) {
        guard let undoManager else { return }
        // The model is the target: it outlives the screen, and the undo manager may not keep its target alive.
        let writer = self
        undoManager.registerUndo(withTarget: model) { _ in
            writer.registerUndo(id, back: forward, forward: back)
            guard let item = writer.current(id) else { return }
            Task { @MainActor in
                _ = await writer.write(item, to: back)
            }
        }
        undoManager.setActionName(String(localized: ProjectsWords.timelineChangeDates))
    }
}
