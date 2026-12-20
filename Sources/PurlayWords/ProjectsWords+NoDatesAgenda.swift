import Foundation

/// Projects words for the No Dates switch the Timeline and the Calendar share, the agenda's rows
/// with both their days or only their start, and an empty project's line.
extension ProjectsWords {
    /// The Timeline's and the Calendar's No Dates switch, and their trays' heads.
    public static let noDates = LocalizedStringResource("No Dates", bundle: .module)

    /// The No Dates switch's count, said in full.
    public static func undatedCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) items have no dates", bundle: .module)
    }

    /// A project with no statuses and no items: what its empty list says under its title.
    public static let projectNoItems = LocalizedStringResource("This project has no items yet.", bundle: .module)

    /// An agenda row of an item starting that day, due later: both its days.
    public static func calendarAgendaStartsDue(start: String, due: String) -> LocalizedStringResource {
        LocalizedStringResource("Starts \(start) · due \(due)", bundle: .module)
    }

    /// An agenda row of an item due that day that started before: both its days.
    public static func calendarAgendaDueStarted(due: String, started: String) -> LocalizedStringResource {
        LocalizedStringResource("Due \(due) · started \(started)", bundle: .module)
    }

    /// An agenda row of an item that only has a start day: when it starts, as its day gives no other word.
    public static func calendarAgendaStarts(_ start: String) -> LocalizedStringResource {
        LocalizedStringResource("Starts on \(start)", bundle: .module)
    }
}
