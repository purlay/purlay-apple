import Foundation

extension ProjectsWords {
    // List sorting and columns (D-432, D-433)
    public static let sortMenu = LocalizedStringResource("Sort", bundle: .module)
    public static let sortManualOrder = LocalizedStringResource("Manual Order", bundle: .module)
    public static let sortAscending = LocalizedStringResource("Ascending", bundle: .module)
    public static let sortDescending = LocalizedStringResource("Descending", bundle: .module)
    public static let sortRemove = LocalizedStringResource("Remove from Sort", bundle: .module)
    public static let sortKeyItem = LocalizedStringResource("Item", bundle: .module)
    public static let sortKeyAssignee = LocalizedStringResource("Assignee", bundle: .module)
    public static let sortKeyStart = LocalizedStringResource("Start", bundle: .module)
    public static let sortKeyDue = LocalizedStringResource("Due", bundle: .module)
    public static let sortKeyPriority = LocalizedStringResource("Priority", bundle: .module)
    public static let sortKeyEstimate = LocalizedStringResource("Estimate", bundle: .module)
    public static let sortKeyCreated = LocalizedStringResource("Created", bundle: .module)
    public static let sortKeyEdited = LocalizedStringResource("Last Edited", bundle: .module)

    /// The place of a key in a sort of up to three (the second and third keys say where they stand).
    public static func sortKeyPosition(_ position: Int) -> LocalizedStringResource {
        switch position {
        case 1: LocalizedStringResource("Sorted first", bundle: .module)
        case 2: LocalizedStringResource("Sorted second", bundle: .module)
        default: LocalizedStringResource("Sorted third", bundle: .module)
        }
    }

    public static let fieldsMenu = LocalizedStringResource("Fields", bundle: .module)
    public static let fieldsShowDefault = LocalizedStringResource("Show Default Fields", bundle: .module)
    public static let rowDensity = LocalizedStringResource("Row Density", bundle: .module)
    public static let rowDensityCompact = LocalizedStringResource("Compact Rows", bundle: .module)
    public static let rowDensityComfortable = LocalizedStringResource("Comfortable Rows", bundle: .module)
    public static let rowDensitySpacious = LocalizedStringResource("Spacious Rows", bundle: .module)

    // Row actions (D-417)
    public static let openItem = LocalizedStringResource("Open Item", bundle: .module)
    public static let assignToMe = LocalizedStringResource("Assign to Me", bundle: .module)
    public static let copyItemID = LocalizedStringResource("Copy ID", bundle: .module)

    // Blocked (D-413, the List's chip)
    public static func blockedBy(_ title: String) -> LocalizedStringResource {
        LocalizedStringResource("Blocked by \(title)", bundle: .module)
    }

    public static func blockedByMore(_ title: String, _ more: Int) -> LocalizedStringResource {
        LocalizedStringResource("Blocked by \(title) and \(more) more", bundle: .module)
    }

    public static func blockedWaitsOn(_ title: String) -> LocalizedStringResource {
        LocalizedStringResource("Waits on \(title)", bundle: .module)
    }

    // Done lately (D-413)
    public static let doneLatelyTitle = LocalizedStringResource("Done Lately", bundle: .module)
    public static let doneLatelyEmpty = LocalizedStringResource(
        "Nothing finished in the last seven days.", bundle: .module)
    public static let doneLatelyFailed = LocalizedStringResource("Done items did not load.", bundle: .module)

    public static func doneLatelyMore(_ more: Int) -> LocalizedStringResource {
        LocalizedStringResource("and \(more) more", bundle: .module)
    }

    // Create sheet dates (D-397)
    public static let startAfterDue = LocalizedStringResource(
        "The start date cannot be after the due date.", bundle: .module)

    // Truncated reads (UX §13)
    public static func showingFirstItems(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("Showing the first \(count) items.", bundle: .module)
    }
}
