import Foundation

/// What the Board says: its columns' work-in-progress limits (D-396), wells and folds (D-418), and a card's menu (D-417) and
/// choice (D-416).
extension ProjectsWords {
    // A column's work-in-progress limit
    public static let wipLimitMenu = LocalizedStringResource("Set Work-in-Progress Limit…", bundle: .module)
    public static let wipLimitTitle = LocalizedStringResource("Work-in-Progress Limit", bundle: .module)
    public static let wipLimitField = LocalizedStringResource("Limit", bundle: .module)
    public static let wipModeHeading = LocalizedStringResource("When the Column Is Full", bundle: .module)
    public static let wipModeWarn = LocalizedStringResource("Warn", bundle: .module)
    public static let wipModeWarnHint = LocalizedStringResource(
        "Cards still come in, and the column says it is over.", bundle: .module)
    public static let wipModeRefuse = LocalizedStringResource("Refuse", bundle: .module)
    public static let wipModeRefuseHint = LocalizedStringResource(
        "No one can add or move a card in past the limit.", bundle: .module)
    public static let wipSave = LocalizedStringResource("Save Limit", bundle: .module)
    public static let wipRemove = LocalizedStringResource("Remove Limit", bundle: .module)
    public static let wipAtLimit = LocalizedStringResource("At limit", bundle: .module)
    public static let wipLimitWarns = LocalizedStringResource("A limit that warns", bundle: .module)
    public static let wipLimitRefuses = LocalizedStringResource("A limit that refuses", bundle: .module)
    public static let columnFull = LocalizedStringResource("This column is full", bundle: .module)

    public static func wipPlacesLeft(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) places left", bundle: .module)
    }

    public static func wipOverLimit(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) cards over the limit", bundle: .module)
    }

    public static func wipLimitOf(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("Limit of \(count) cards", bundle: .module)
    }

    public static func columnRoomFor(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("Room for only \(count) more cards", bundle: .module)
    }

    // A column's well and fold
    public static let columnOptions = LocalizedStringResource("Column Options", bundle: .module)
    public static let collapseColumn = LocalizedStringResource("Collapse Column", bundle: .module)
    public static let expandColumn = LocalizedStringResource("Expand Column", bundle: .module)
    public static let emptyColumnHint = LocalizedStringResource("Drop an item here or add one", bundle: .module)

    public static func emptyColumn(_ status: String) -> LocalizedStringResource {
        LocalizedStringResource("Nothing in \(status)", bundle: .module)
    }

    public static func estimatedAt(_ time: String) -> LocalizedStringResource {
        LocalizedStringResource("Estimated at \(time)", bundle: .module)
    }

    public static func dueOn(_ day: String) -> LocalizedStringResource {
        LocalizedStringResource("Due \(day)", bundle: .module)
    }

    // A card's menu and choice
    public static let moreActions = LocalizedStringResource("More Actions", bundle: .module)
    public static let openItem = LocalizedStringResource("Open Item", bundle: .module)
    public static let assignToMe = LocalizedStringResource("Assign to Me", bundle: .module)
    public static let markDone = LocalizedStringResource("Mark Done", bundle: .module)
    public static let moveToStatus = LocalizedStringResource("Move to Status", bundle: .module)
    public static let copyID = LocalizedStringResource("Copy ID", bundle: .module)
    public static let copyIDs = LocalizedStringResource("Copy IDs", bundle: .module)
    public static let selectCard = LocalizedStringResource("Select Card", bundle: .module)
    public static let deselectCard = LocalizedStringResource("Deselect Card", bundle: .module)
    public static let cardSelected = LocalizedStringResource("Selected", bundle: .module)

    public static func copiedID(_ key: String) -> LocalizedStringResource {
        LocalizedStringResource("Copied \(key)", bundle: .module)
    }

    public static func deleteItems(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("Delete \(count) Work Items", bundle: .module)
    }

    public static func deleteItemsConfirm(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "This permanently removes \(count) work items and cannot be undone.", bundle: .module)
    }
}
