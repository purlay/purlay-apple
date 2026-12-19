import Foundation
import PurlayContract

/// A key a List sorts by (D-432). Manual order is the absence of keys.
public enum WorkItemSortKey: String, CaseIterable, Identifiable, Hashable, Sendable {
    case title
    case status
    case assignee
    case start
    case due
    case priority
    case estimate
    case created
    case edited

    public var id: String { rawValue }
}

public enum WorkItemSortDirection: String, Hashable, Sendable {
    case ascending
    case descending
}

public struct WorkItemSortChoice: Hashable, Sendable, Identifiable {
    public let key: WorkItemSortKey
    public let direction: WorkItemSortDirection

    public init(key: WorkItemSortKey, direction: WorkItemSortDirection) {
        self.key = key
        self.direction = direction
    }

    public var id: WorkItemSortKey { key }
}

/// The ordered keys of a List's sort: up to three, the first deciding and each later key breaking the ties before it.
/// Empty means Manual order. Clicks and the Sort menu go through these transitions, so they are tested without a view.
public struct WorkItemSortChain: Equatable, Sendable {
    public static let maximumKeys = 3

    public private(set) var choices: [WorkItemSortChoice]

    public init(_ choices: [WorkItemSortChoice] = []) {
        self.choices = Array(choices.prefix(Self.maximumKeys))
    }

    public var isManual: Bool { choices.isEmpty }

    public func choice(for key: WorkItemSortKey) -> WorkItemSortChoice? {
        choices.first { $0.key == key }
    }

    /// The key's place in the chain, from 1, or nil when it is not a key of the chain.
    public func position(of key: WorkItemSortKey) -> Int? {
        choices.firstIndex { $0.key == key }.map { $0 + 1 }
    }

    /// A plain click on a column head: ascending, then descending, then Manual order.
    public func clicked(_ key: WorkItemSortKey) -> WorkItemSortChain {
        if choices == [WorkItemSortChoice(key: key, direction: .ascending)] {
            return WorkItemSortChain([WorkItemSortChoice(key: key, direction: .descending)])
        }
        if choices == [WorkItemSortChoice(key: key, direction: .descending)] {
            return WorkItemSortChain()
        }
        return WorkItemSortChain([WorkItemSortChoice(key: key, direction: .ascending)])
    }

    /// A Shift-click on a column head: a key not yet in the chain is added at its end, ascending (refused past three);
    /// a key already there turns, then leaves the chain.
    public func shiftClicked(_ key: WorkItemSortKey) -> WorkItemSortChain {
        if let existing = choice(for: key) {
            return setting(key, direction: existing.direction == .ascending ? .descending : nil)
        }
        return setting(key, direction: .ascending)
    }

    /// The Sort menu's choice for one key: a direction sets it (added at the end when absent, refused past three),
    /// nil removes it.
    public func setting(_ key: WorkItemSortKey, direction: WorkItemSortDirection?) -> WorkItemSortChain {
        guard let direction else {
            return WorkItemSortChain(choices.filter { $0.key != key })
        }
        if let index = choices.firstIndex(where: { $0.key == key }) {
            var next = choices
            next[index] = WorkItemSortChoice(key: key, direction: direction)
            return WorkItemSortChain(next)
        }
        guard choices.count < Self.maximumKeys else { return self }
        return WorkItemSortChain(choices + [WorkItemSortChoice(key: key, direction: direction)])
    }

    public var canAddKey: Bool { choices.count < Self.maximumKeys }
}

/// What a sort reads beside the item itself: a status's place in the project's order and a person's name.
public struct WorkItemSortContext: Sendable {
    public var statusOrder: [Uuid: Int]
    public var assigneeNames: [Uuid: String]

    public init(statusOrder: [Uuid: Int] = [:], assigneeNames: [Uuid: String] = [:]) {
        self.statusOrder = statusOrder
        self.assigneeNames = assigneeNames
    }
}

/// The comparator of a List's sort (D-432). Pure: the items in, the same items in order out.
public enum WorkItemSorter {
    /// Sorts by the chain. A missing value (no date, no estimate, no priority, nobody, an unknown status) is last in
    /// both directions. Items tied on every key keep their order in `items`, which is the Manual order.
    public static func sorted(
        _ items: [WorkItem],
        by chain: WorkItemSortChain,
        context: WorkItemSortContext = WorkItemSortContext()
    ) -> [WorkItem] {
        guard !chain.isManual else { return items }
        return items.enumerated().sorted { lhs, rhs in
            for choice in chain.choices {
                let result = compare(lhs.element, rhs.element, choice, context)
                if result != .orderedSame {
                    return result == .orderedAscending
                }
            }
            return lhs.offset < rhs.offset
        }
        .map(\.element)
    }

    public static func compare(
        _ lhs: WorkItem,
        _ rhs: WorkItem,
        _ choice: WorkItemSortChoice,
        _ context: WorkItemSortContext
    ) -> ComparisonResult {
        let direction = choice.direction
        switch choice.key {
        case .title:
            return ordered(lhs.title, rhs.title, direction) { $0.localizedStandardCompare($1) }
        case .status:
            return ordered(
                lhs.statusId.flatMap { context.statusOrder[$0] },
                rhs.statusId.flatMap { context.statusOrder[$0] },
                direction
            ) { ordinal($0, $1) }
        case .assignee:
            return ordered(
                lhs.assigneeId.flatMap { context.assigneeNames[$0] },
                rhs.assigneeId.flatMap { context.assigneeNames[$0] },
                direction
            ) { $0.localizedStandardCompare($1) }
        case .start:
            return ordered(nonEmpty(lhs.startsOn), nonEmpty(rhs.startsOn), direction) { ordinal($0, $1) }
        case .due:
            return ordered(nonEmpty(lhs.dueOn), nonEmpty(rhs.dueOn), direction) { ordinal($0, $1) }
        case .priority:
            return ordered(priorityWeight(lhs.priority), priorityWeight(rhs.priority), direction) { ordinal($0, $1) }
        case .estimate:
            return ordered(lhs.estimateMinutes, rhs.estimateMinutes, direction) { ordinal($0, $1) }
        case .created:
            return ordered(lhs.createdAt.date, rhs.createdAt.date, direction) { ordinal($0, $1) }
        case .edited:
            return ordered(lhs.updatedAt.date, rhs.updatedAt.date, direction) { ordinal($0, $1) }
        }
    }

    /// Urgent is the heaviest; no priority (and a value this build does not know) has none, so it sorts last.
    public static func priorityWeight(_ priority: WorkItemPriority) -> Int? {
        switch priority {
        case .none, .unknown: nil
        case .low: 1
        case .medium: 2
        case .high: 3
        case .urgent: 4
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private static func ordinal<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if lhs > rhs { return .orderedDescending }
        return .orderedSame
    }

    /// Compares two values that may be missing. A missing value is last in both directions; a direction reverses only
    /// the comparison of two present values.
    private static func ordered<T>(
        _ lhs: T?,
        _ rhs: T?,
        _ direction: WorkItemSortDirection,
        _ compare: (T, T) -> ComparisonResult
    ) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil):
            return .orderedSame
        case (.some, nil):
            return .orderedAscending
        case (nil, .some):
            return .orderedDescending
        case (.some(let left), .some(let right)):
            let result = compare(left, right)
            guard direction == .descending else { return result }
            switch result {
            case .orderedAscending: return .orderedDescending
            case .orderedDescending: return .orderedAscending
            case .orderedSame: return .orderedSame
            }
        }
    }
}
