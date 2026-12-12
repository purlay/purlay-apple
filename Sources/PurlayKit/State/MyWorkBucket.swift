import Foundation
import PurlayContract

/// Personal planning buckets in My Work (D-386): unplaced open work sits in `toPlan`, while server-placed items sit
/// in `today`, `nextWeek` or `later`.
public enum MyWorkBucket: String, CaseIterable, Identifiable, Sendable {
    case toPlan
    case today
    case nextWeek
    case later

    public var id: String { rawValue }

    public var sectionKey: MyWorkSectionKey? {
        switch self {
        case .toPlan: nil
        case .today: .today
        case .nextWeek: .nextWeek
        case .later: .later
        }
    }

    public init(placement: MyWorkPlacement?) {
        switch placement?.section {
        case .today: self = .today
        case .nextWeek: self = .nextWeek
        case .later: self = .later
        case .none, .unknown: self = .toPlan
        }
    }
}
