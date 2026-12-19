/// The start and due day of a work item, as civil `YYYY-MM-DD` keys (D-397). Keys of this shape order as their days do.
public enum WorkItemDateRange {
    /// A start after the due day is refused; a missing day on either side is always fine.
    public static func isValid(startsOn: String?, dueOn: String?) -> Bool {
        guard let startsOn, let dueOn else { return true }
        return startsOn <= dueOn
    }
}

/// What a List's "Done lately" record shows: ten rows, the rest said as a count (D-413).
public enum DoneLatelyCap {
    public static let rowLimit = 10

    public static func split<Item>(_ items: [Item]) -> (shown: [Item], more: Int) {
        let shown = Array(items.prefix(rowLimit))
        return (shown, items.count - shown.count)
    }
}
