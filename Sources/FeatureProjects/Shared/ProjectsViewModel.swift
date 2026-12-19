import Foundation
import Observation
import PurlayContract
import PurlayKit
import PurlayWords

/// Coordinates display preferences, filtering, bucket grouping, and multi-select state across Projects screens.
@Observable
@MainActor
public final class ProjectsViewModel {
    public enum ViewMode: String, CaseIterable, Identifiable, Hashable, Sendable {
        case list
        case board
        case timeline
        case calendar

        public var id: String { rawValue }

        public var title: LocalizedStringResource {
            switch self {
            case .list: ProjectsWords.listMode
            case .board: ProjectsWords.boardMode
            case .timeline: ProjectsWords.timelineMode
            case .calendar: ProjectsWords.calendarMode
            }
        }

        public var systemImage: String {
            switch self {
            case .list: "list.bullet"
            case .board: "rectangle.split.3x1"
            case .timeline: "chart.bar.xaxis"
            case .calendar: "calendar"
            }
        }

        /// The List and the Board read the density; the Timeline and the Calendar keep their own rows (D-436).
        public var usesDensity: Bool { self == .list || self == .board }
    }

    public enum CardDensity: String, CaseIterable, Identifiable, Hashable, Sendable {
        case compact
        case comfortable
        case spacious

        public var id: String { rawValue }

        public var title: LocalizedStringResource {
            switch self {
            case .compact: ProjectsWords.densityCompact
            case .comfortable: ProjectsWords.densityComfortable
            case .spacious: ProjectsWords.densitySpacious
            }
        }

        /// The List reads its density as rows (D-436): the same three values, named for the row.
        public var rowTitle: LocalizedStringResource {
            switch self {
            case .compact: ProjectsWords.rowDensityCompact
            case .comfortable: ProjectsWords.rowDensityComfortable
            case .spacious: ProjectsWords.rowDensitySpacious
            }
        }
    }

    public var viewMode: ViewMode = .list
    public var cardDensity: CardDensity = .comfortable
    public var searchText: String = ""
    public var mineOnly: Bool = false
    public var overdueOnly: Bool = false
    public var hideCompleted: Bool = false
    public var selectedPriority: WorkItemPriority?
    public var selectedItemIDs: Set<Uuid> = []
    public var isSelecting: Bool = false
    public var collapsedGroupIDs: Set<String> = []
    /// The List's sort: up to three keys, empty for Manual order (D-432). Sorting never filters.
    public var sortChain = WorkItemSortChain()
    /// The optional columns a List shows (D-433), changed from Fields.
    public var visibleColumns: Set<WorkItemColumn> = WorkItemColumn.defaultVisible

    public init() {}

    public func isGroupCollapsed(_ groupID: String) -> Bool {
        collapsedGroupIDs.contains(groupID)
    }

    public func toggleGroupCollapsed(_ groupID: String) {
        if collapsedGroupIDs.contains(groupID) {
            collapsedGroupIDs.remove(groupID)
        } else {
            collapsedGroupIDs.insert(groupID)
        }
    }

    public func shortName(for user: User) -> String {
        let trimmed = user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return user.username }
        let parts = trimmed.split(whereSeparator: \.isWhitespace)
        guard parts.count > 1, let first = parts.first, let lastInitial = parts.last?.first else {
            return trimmed
        }
        return "\(first) \(String(lastInitial).uppercased())."
    }

    public var hasActiveFilters: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || mineOnly
            || overdueOnly
            || hideCompleted
            || selectedPriority != nil
    }

    public func resetFilters() {
        searchText = ""
        mineOnly = false
        overdueOnly = false
        hideCompleted = false
        selectedPriority = nil
    }

    public func isOverdue(_ item: WorkItem, todayKey: String) -> Bool {
        guard item.state != .done else { return false }
        return ProjectDateKey.urgency(dueOn: item.dueOn, today: todayKey) == .overdue
    }

    public func dueUrgency(for item: WorkItem, todayKey: String) -> ProjectDateKey.DueUrgency {
        guard item.state != .done else { return .none }
        return ProjectDateKey.urgency(dueOn: item.dueOn, today: todayKey)
    }

    public func formattedKey(for item: WorkItem, projects: [Project]) -> String? {
        guard let number = item.number, let projectID = item.projectId,
            let projectKey = projects.first(where: { $0.id == projectID })?.key
        else {
            return nil
        }
        return "\(projectKey.uppercased())-\(number)"
    }

    public func filteredItems(
        _ items: [WorkItem],
        projects: [Project] = [],
        currentUserID: Uuid?,
        todayKey: String
    ) -> [WorkItem] {
        return items.filter { item in
            if hideCompleted && item.state == .done {
                return false
            }
            if mineOnly {
                guard let currentUserID, item.assigneeId == currentUserID else { return false }
            }
            if overdueOnly && !isOverdue(item, todayKey: todayKey) {
                return false
            }
            if let selectedPriority, item.priority != selectedPriority {
                return false
            }
            return matchesSearch(item, projects: projects)
        }
    }

    /// Whether an item matches the search text (title, body or key). An empty search matches everything. The Done
    /// lately record is narrowed by this alone (D-413): its rows are finished, so the other filters do not apply.
    public func matchesSearch(_ item: WorkItem, projects: [Project] = []) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let matchesTitle = item.title.localizedStandardContains(query)
        let matchesBody = item.body.localizedStandardContains(query)
        let matchesKey = formattedKey(for: item, projects: projects)?.localizedStandardContains(query) ?? false
        return matchesTitle || matchesBody || matchesKey
    }

    /// The items in the List's order: the Manual order as given, or the sort chain applied to them.
    public func sortedItems(_ items: [WorkItem], context: WorkItemSortContext) -> [WorkItem] {
        WorkItemSorter.sorted(items, by: sortChain, context: context)
    }

    /// A click or Shift-click on a column head (D-432).
    public func tapSortHead(_ key: WorkItemSortKey, extendingSort: Bool) {
        sortChain = extendingSort ? sortChain.shiftClicked(key) : sortChain.clicked(key)
    }

    /// The Sort menu: a direction sets the key (nil removes it).
    public func setSort(_ key: WorkItemSortKey, direction: WorkItemSortDirection?) {
        sortChain = sortChain.setting(key, direction: direction)
    }

    public func clearSort() {
        sortChain = WorkItemSortChain()
    }

    public func toggleColumn(_ column: WorkItemColumn) {
        if visibleColumns.contains(column) {
            visibleColumns.remove(column)
        } else {
            visibleColumns.insert(column)
        }
    }

    public func resetColumns() {
        visibleColumns = WorkItemColumn.defaultVisible
    }

    public func groupMyWorkItems(
        _ items: [WorkItem],
        placements: [String: MyWorkPlacement]
    ) -> [MyWorkBucket: [WorkItem]] {
        var grouped: [MyWorkBucket: [WorkItem]] = [:]
        for bucket in MyWorkBucket.allCases {
            grouped[bucket] = []
        }
        for item in items {
            let bucket = MyWorkBucket(placement: placements[item.id.value])
            grouped[bucket, default: []].append(item)
        }
        for bucket in MyWorkBucket.allCases {
            grouped[bucket]?.sort { lhs, rhs in
                let lhsRank = placements[lhs.id.value]?.rank ?? lhs.rank ?? ""
                let rhsRank = placements[rhs.id.value]?.rank ?? rhs.rank ?? ""
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }
                return lhs.updatedAt.date > rhs.updatedAt.date
            }
        }
        return grouped
    }

    public func toggleSelection(for itemID: Uuid) {
        if selectedItemIDs.contains(itemID) {
            selectedItemIDs.remove(itemID)
        } else {
            selectedItemIDs.insert(itemID)
        }
    }

    public func selectItems(_ itemIDs: [Uuid]) {
        isSelecting = true
        selectedItemIDs.formUnion(itemIDs)
    }

    public func clearSelection() {
        selectedItemIDs.removeAll()
        isSelecting = false
    }

    public func selectedItems(from items: [WorkItem]) -> [WorkItem] {
        items.filter { selectedItemIDs.contains($0.id) }
    }
}
