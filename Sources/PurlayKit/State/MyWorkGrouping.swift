import Foundation
import PurlayContract

/// My Work's sections from the person's items and placements, as the web draws them (D-386, `my-work/model.ts`).
///
/// - An item is in the section it is placed in, and in To plan when it has none. Overdue and Today are marks on the due
///   date, never sections: an overdue item stays where it is placed.
/// - To plan has no order of its own: it is in due order, the earliest (so the most overdue) first, the undated last,
///   then by id.
/// - Do today, Do next week and Do later are in the person's rank order, the keys compared byte by byte as the server's
///   `COLLATE "C"` does, then by id.
public enum MyWorkGrouping {
    public static func group(
        _ items: [WorkItem],
        placements: [String: MyWorkPlacement]
    ) -> [MyWorkBucket: [WorkItem]] {
        var grouped = Dictionary(uniqueKeysWithValues: MyWorkBucket.allCases.map { ($0, [WorkItem]()) })
        for item in items {
            grouped[MyWorkBucket(placement: placements[item.id.value]), default: []].append(item)
        }
        for bucket in MyWorkBucket.allCases {
            grouped[bucket]?.sort { lhs, rhs in
                bucket == .toPlan
                    ? dueOrder(lhs, rhs)
                    : rankOrder(placements[lhs.id.value]?.rank, placements[rhs.id.value]?.rank, lhs, rhs)
            }
        }
        return grouped
    }

    /// Due day ascending, the undated last, then by id.
    private static func dueOrder(_ lhs: WorkItem, _ rhs: WorkItem) -> Bool {
        switch (lhs.dueOn, rhs.dueOn) {
        case (let left?, let right?) where left != right: left < right
        case (.some, nil): true
        case (nil, .some): false
        default: lhs.id < rhs.id
        }
    }

    /// Rank byte by byte (a missing rank first, as the web's empty key), then by id.
    private static func rankOrder(_ lhsRank: String?, _ rhsRank: String?, _ lhs: WorkItem, _ rhs: WorkItem) -> Bool {
        let left = lhsRank ?? ""
        let right = rhsRank ?? ""
        if left != right {
            return left.utf8.lexicographicallyPrecedes(right.utf8)
        }
        return lhs.id < rhs.id
    }
}
