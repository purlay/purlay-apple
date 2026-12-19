import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords

/// Pure visual and copy mappings from Projects contract enums to `PurlayTone`, SF Symbols, and `ProjectsWords`.
enum ProjectToneMapping {
    static func tone(for statusTone: StatusTone) -> PurlayTone {
        switch statusTone {
        case .neutral, .unknown: .neutral
        case .blue: .blue
        case .violet: .violet
        case .teal: .teal
        case .green: .green
        case .amber: .amber
        case .red: .red
        case .pink: .pink
        }
    }

    static func tone(for health: OverviewHealth) -> PurlayTone {
        switch health {
        case .onTrack: .green
        case .atRisk: .amber
        case .late: .red
        case .done: .blue
        case .unknown: .neutral
        }
    }

    static func title(for health: OverviewHealth) -> LocalizedStringResource {
        switch health {
        case .onTrack: ProjectsWords.onTrack
        case .atRisk: ProjectsWords.atRisk
        case .late: ProjectsWords.offTrack
        case .done: ProjectsWords.completedWork
        case .unknown: ProjectsWords.onTrack
        }
    }

    static func systemImage(for health: OverviewHealth) -> String {
        switch health {
        case .onTrack: "checkmark.circle.fill"
        case .atRisk: "exclamationmark.triangle.fill"
        case .late: "xmark.octagon.fill"
        case .done: "checkmark.seal.fill"
        case .unknown: "circle"
        }
    }

    static func systemImage(for glyph: StatusGlyph) -> String {
        switch glyph {
        case .dashed: "circle.dashed"
        case .half: "circle.lefthalf.filled"
        case .threeQuarters: "circle.inset.filled"
        case .check: "checkmark.circle.fill"
        case .unknown: "circle"
        }
    }

    static func systemImage(for glyph: WorkItemGlyph) -> String {
        switch glyph {
        case .item: "square.text.square"
        case .task: "checkmark.square"
        case .bug: "ladybug"
        case .milestone: "flag"
        case .stage: "rectangle.stack"
        case .document: "doc.text"
        case .epic: "bolt"
        case .unknown: "square"
        }
    }

    static func title(for priority: WorkItemPriority) -> LocalizedStringResource {
        switch priority {
        case .none, .unknown: ProjectsWords.priorityNone
        case .low: ProjectsWords.priorityLow
        case .medium: ProjectsWords.priorityMedium
        case .high: ProjectsWords.priorityHigh
        case .urgent: ProjectsWords.priorityUrgent
        }
    }

    static func tone(for priority: WorkItemPriority) -> PurlayTone {
        switch priority {
        case .none, .unknown: .neutral
        case .low: .blue
        case .medium: .violet
        case .high: .amber
        case .urgent: .red
        }
    }

    static func systemImage(for priority: WorkItemPriority) -> String {
        switch priority {
        case .none, .unknown: "minus"
        case .low: "arrow.down"
        case .medium: "equal"
        case .high: "arrow.up"
        case .urgent: "exclamationmark.2"
        }
    }

    static func title(for bucket: MyWorkBucket) -> LocalizedStringResource {
        switch bucket {
        case .toPlan: ProjectsWords.bucketToPlan
        case .today: ProjectsWords.bucketToday
        case .nextWeek: ProjectsWords.bucketNextWeek
        case .later: ProjectsWords.bucketLater
        }
    }

    static func tone(for bucket: MyWorkBucket) -> PurlayTone {
        switch bucket {
        case .toPlan: .neutral
        case .today: .red
        case .nextWeek: .blue
        case .later: .violet
        }
    }

    static func systemImage(for bucket: MyWorkBucket) -> String {
        switch bucket {
        case .toPlan: "tray"
        case .today: "sun.max"
        case .nextWeek: "calendar"
        case .later: "clock"
        }
    }

    static func tone(for urgency: ProjectDateKey.DueUrgency) -> PurlayTone {
        switch urgency {
        case .none, .upcoming: .neutral
        case .today: .amber
        case .overdue: .red
        }
    }
}
