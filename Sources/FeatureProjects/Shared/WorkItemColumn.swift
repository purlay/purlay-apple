/// The optional columns of a List that a person shows or hides in Fields (D-433). Item and Status are not here: Item is
/// always first and the status column belongs to the grouping.
public enum WorkItemColumn: String, CaseIterable, Identifiable, Hashable, Sendable {
    case assignee
    case start
    case due
    case priority
    case estimate

    public var id: String { rawValue }

    /// The order the columns are drawn in, after Item and Status.
    public static let standardOrder: [WorkItemColumn] = [.assignee, .start, .due, .priority, .estimate]

    /// Start is hidden until a person shows it, as in the web List.
    public static let defaultVisible: Set<WorkItemColumn> = [.assignee, .due, .priority, .estimate]

    /// The sort key a column's head sorts by.
    public var sortKey: WorkItemSortKey {
        switch self {
        case .assignee: .assignee
        case .start: .start
        case .due: .due
        case .priority: .priority
        case .estimate: .estimate
        }
    }
}
