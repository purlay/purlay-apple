import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A workspace day in words, in the person's language. Formatted in UTC from the day's own midnight, so the device's time
/// zone never moves a day (D-375, D-406).
struct CalendarFormat {
    let locale: Locale

    private var base: Date.FormatStyle {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = locale
        return Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt)
    }

    /// "December 2026".
    func monthTitle(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.month(.wide).year())
    }

    /// "Saturday, December 19, 2026".
    func long(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.weekday(.wide).day().month(.wide).year())
    }

    /// "Dec 19, 2026".
    func medium(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day().month(.abbreviated).year())
    }

    /// "Dec 19".
    func short(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day().month(.abbreviated))
    }

    /// "Sat".
    func weekdayShort(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.weekday(.abbreviated))
    }

    /// "19".
    func dayOfMonth(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day())
    }
}

/// What every part of the Calendar reads off the project: today, each item's look and words, and what may be changed here.
struct CalendarContext {
    let today: Int
    let format: CalendarFormat
    let statusesByID: [Uuid: ProjectStatus]
    /// Dates are changed and items added on the grid (a Mac or an iPad); a phone reads.
    let canEdit: Bool
    let keyFor: (WorkItem) -> String?

    func status(of item: WorkItem) -> ProjectStatus? {
        item.statusId.flatMap { statusesByID[$0] }
    }

    func tone(of item: WorkItem) -> PurlayTone {
        status(of: item).map { ProjectToneMapping.tone(for: $0.tone) } ?? .neutral
    }

    func glyph(of item: WorkItem) -> String {
        status(of: item).map { ProjectToneMapping.systemImage(for: $0.glyph) } ?? "circle"
    }

    func isOpen(_ item: WorkItem) -> Bool {
        item.state != .done
    }

    func daysLate(_ entry: CalendarEntry) -> Int {
        CalendarLayout.daysLate(entry, today: today, isOpen: isOpen(entry.item))
    }

    /// When an item is, in words: from its start to its due day, its due day, or its start.
    func when(_ entry: CalendarEntry) -> LocalizedStringResource? {
        switch (entry.start, entry.due) {
        case (let start?, let due?) where start < due:
            ProjectsWords.calendarWhenSpan(format.medium(start), format.medium(due))
        case (_, let due?):
            ProjectsWords.calendarWhenDue(format.medium(due))
        case (let start?, nil):
            ProjectsWords.calendarWhenStarts(format.medium(start))
        case (nil, nil):
            nil
        }
    }

    /// A chip's name for a screen reader: its key and title, its status, when it is, how late it is.
    func label(for entry: CalendarEntry) -> String {
        let item = entry.item
        var parts = [[keyFor(item), item.title].compactMap { $0 }.joined(separator: " ")]
        if let status = status(of: item) { parts.append(status.name) }
        if let when = when(entry) { parts.append(String(localized: when)) }
        let late = daysLate(entry)
        if late > 0 { parts.append(String(localized: ProjectsWords.daysOverdue(late))) }
        return parts.joined(separator: ", ")
    }
}

/// What the Calendar's parts ask of the screen.
struct CalendarActions {
    let inspect: (WorkItem) -> Void
    /// Give an item new days (a drag, a key, a menu), said with Undo once the server took it.
    let change: (WorkItem, CalendarDates) -> Void
    let copyID: (WorkItem) -> Void
    /// A drop of a dragged chip or tray item on a day; false for what is not one.
    let drop: (CalendarDragPayload, Int) -> Bool
    /// Add an item due on a day; true once it is made.
    let create: (String, Int) async -> Bool
}

/// Changes an item's days through the engine and registers Undo once the server took it. Undo gives back both days unless
/// the item was changed again since (D-406).
@MainActor
enum CalendarDateMover {
    /// `onChanged` hears of a change the server took, with the days it had before, so the screen can offer Undo.
    static func change(
        _ item: WorkItem, to dates: CalendarDates, projectID: Uuid, model: AppModel, undoManager: UndoManager?,
        onChanged: (@MainActor (WorkItem, CalendarDates) -> Void)? = nil
    ) {
        let before = CalendarDates(item)
        guard dates != before else { return }
        Task {
            guard let changed = await send(item, from: before, to: dates, model: model) else { return }
            registerUndo(
                itemID: item.id, projectID: projectID, expected: dates, restore: before, model: model,
                undoManager: undoManager)
            onChanged?(changed, before)
        }
    }

    private static func send(
        _ item: WorkItem, from before: CalendarDates, to dates: CalendarDates, model: AppModel
    ) async -> WorkItem? {
        await model.updateWorkItem(
            item,
            startsOn: dates.startsOn == before.startsOn ? nil : .some(dates.startsOn),
            dueOn: dates.dueOn == before.dueOn ? nil : .some(dates.dueOn))
    }

    private static func registerUndo(
        itemID: Uuid, projectID: Uuid, expected: CalendarDates, restore: CalendarDates, model: AppModel,
        undoManager: UndoManager?
    ) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: model) { [weak undoManager] model in
            MainActor.assumeIsolated {
                guard let current = model.workItemsByProject[projectID]?.first(where: { $0.id == itemID }),
                    CalendarDates(current) == expected
                else { return }
                // Registered while undoing, so it lands on the redo stack.
                registerUndo(
                    itemID: itemID, projectID: projectID, expected: restore, restore: expected, model: model,
                    undoManager: undoManager)
                Task { _ = await send(current, from: expected, to: restore, model: model) }
            }
        }
        undoManager.setActionName(String(localized: ProjectsWords.calendarChangeDates))
    }
}

enum CalendarPasteboard {
    static func copy(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}

extension View {
    /// The pointer's highlight on an iPad; the Mac draws its own hover.
    @ViewBuilder
    func calendarPointerHover() -> some View {
        #if os(iOS)
        hoverEffect(.highlight)
        #else
        self
        #endif
    }
}
