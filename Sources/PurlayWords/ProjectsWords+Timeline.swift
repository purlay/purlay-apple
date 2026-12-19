import Foundation

/// What a project's Timeline says (D-397, D-398, D-407, D-408, D-412).
extension ProjectsWords {
    public static let timelineZoom = LocalizedStringResource("Zoom", bundle: .module)
    public static let timelineZoomDay = LocalizedStringResource("Day", bundle: .module)
    public static let timelineZoomWeek = LocalizedStringResource("Week", bundle: .module)
    public static let timelineZoomMonth = LocalizedStringResource("Month", bundle: .module)
    public static let timelineZoomQuarter = LocalizedStringResource("Quarter", bundle: .module)
    public static let timelineGoToToday = LocalizedStringResource("Go to Today", bundle: .module)
    public static let timelineNoDates = LocalizedStringResource("No Dates", bundle: .module)
    public static let timelineOutline = LocalizedStringResource("Item", bundle: .module)
    public static let timelineTrayHint = LocalizedStringResource(
        "Items without a start or a due date. Give one a date in its panel to place it.", bundle: .module)
    public static let timelineTrayEmpty = LocalizedStringResource("Everything has a date.", bundle: .module)
    public static let timelineEmptyTitle = LocalizedStringResource("Nothing on the Timeline Yet", bundle: .module)
    public static let timelineEmptyBody = LocalizedStringResource(
        "Give an item a start or a due date in its panel, and it appears here.", bundle: .module)
    public static let timelineNoDatesRow = LocalizedStringResource("no start or due date", bundle: .module)
    public static let timelineNoDueDate = LocalizedStringResource("No due date", bundle: .module)
    public static let timelineAssumedShort = LocalizedStringResource(
        "Start assumed from the estimate", bundle: .module)
    public static let timelineOpenItem = LocalizedStringResource("Open Item", bundle: .module)
    public static let timelineCopyID = LocalizedStringResource("Copy ID", bundle: .module)
    public static let timelineUndo = SharedWords.undo
    public static let timelineChangeDates = LocalizedStringResource("Change Dates", bundle: .module)
    public static let timelineMoveEarlier = LocalizedStringResource("Move One Day Earlier", bundle: .module)
    public static let timelineMoveLater = LocalizedStringResource("Move One Day Later", bundle: .module)
    public static let timelineShowSubItems = LocalizedStringResource("Show Sub-items", bundle: .module)
    public static let timelineHideSubItems = LocalizedStringResource("Hide Sub-items", bundle: .module)

    public static func timelineDays(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) days", bundle: .module)
    }

    /// Today's flag on the scale's day line: "Today, Dec 19".
    public static func timelineTodayFlag(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("Today, \(date)", bundle: .module)
    }

    /// A milestone's days in a row's sentence.
    public static func timelineDueOn(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("due \(date)", bundle: .module)
    }

    /// A hatched bar's days in a row's sentence: its due day, then the day its start is assumed on.
    public static func timelineAssumed(due: String, start: String) -> LocalizedStringResource {
        LocalizedStringResource("due \(due), starts on an assumed day, \(start), from its estimate", bundle: .module)
    }

    /// An open bar's days in a row's sentence.
    public static func timelineStartsOn(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("starts \(date), no due date", bundle: .module)
    }

    /// How many items are under a stage that are done, after `itemsCount` says how many there are.
    public static func timelineItemsDone(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) items done", bundle: .module)
    }

    /// The No dates switch's count, said in full.
    public static func timelineUndatedCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) items have no dates", bundle: .module)
    }

    /// Copy ID, said back: "Copied KMY-7".
    public static func timelineCopied(_ key: String) -> LocalizedStringResource {
        LocalizedStringResource("Copied \(key)", bundle: .module)
    }

    /// A move or a resize, said back with its Undo: "Dates changed: KMY-7".
    public static func timelineDatesChanged(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Dates changed: \(name)", bundle: .module)
    }

    /// Copies the address of an item on the web.
    public static let timelineCopyLink = LocalizedStringResource("Copy Item Link", bundle: .module)

    /// Copy Item Link, said back: "Copied the link to KMY-7".
    public static func timelineLinkCopied(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Copied the link to \(name)", bundle: .module)
    }

    /// Over a guest's Timeline, which they read and cannot change (D-398).
    public static let timelineGuestNote = LocalizedStringResource("Only members change dates.", bundle: .module)
}
