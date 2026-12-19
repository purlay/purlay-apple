import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords

/// Where a Board column stands against its status's work-in-progress limit (D-396): one rule for the head's count, its
/// words and colour, and whether a card may be dropped in. Its cards are the server's: every item of the status whose type
/// holds no others, whatever the view's filter hides.
struct WipMeter: Equatable, Sendable {
    /// `room` below the last place; `last`, one place left; `at` the limit; `over` it (a soft limit passed, or lowered).
    enum Level: Equatable, Sendable {
        case room
        case last
        case at
        case over
    }

    /// How the head says it: quietly, as a warning (amber), or as a refusal (red). Never colour alone: each has its words.
    enum Severity: Equatable, Sendable {
        case calm
        case warn
        case refuse
    }

    let count: Int
    let limit: Int
    /// Whether the server refuses one more card. A mode this client was not built for is read as a warning: the server
    /// still refuses what it refuses, and says so.
    let refuses: Bool

    /// `nil` when the status has no limit.
    init?(count: Int, limit: Int?, mode: WipMode) {
        guard let limit else { return nil }
        self.count = count
        self.limit = limit
        self.refuses = mode == .hard
    }

    var level: Level {
        if count > limit { return .over }
        if count == limit { return .at }
        if count == limit - 1 { return .last }
        return .room
    }

    /// Amber at or past a limit that warns, red at or past one that refuses.
    var severity: Severity {
        switch level {
        case .room, .last: .calm
        case .at, .over: refuses ? .refuse : .warn
        }
    }

    var placesLeft: Int { max(0, limit - count) }
    var overBy: Int { max(0, count - limit) }

    /// The cards a status holds for its limit: its items whose type holds no others, of every item the project has.
    static func cards(in items: [WorkItem], statusID: Uuid, types: [ProjectType]) -> Int {
        let containers = Set(types.filter(\.contains).map(\.id))
        return items.filter { item in
            guard item.statusId == statusID else { return false }
            guard let typeID = item.typeId else { return true }
            return !containers.contains(typeID)
        }.count
    }
}

/// What letting cards go on a Board column does.
enum BoardDropDecision: Equatable, Sendable {
    /// These cards change to the column's status.
    case move([Uuid])
    /// Nothing changes: every card is in the column already, or none is the project's.
    case nothing
    /// The column's limit refuses them: only `placesLeft` more fit, fewer than came (D-396).
    case refused(placesLeft: Int)
}

/// The Board's pure decisions: which cards a drag carries, whether a column takes them, a fold's key, a choice's range.
enum ProjectBoardRules {
    /// The cards a drop brings into `status`: the dragged items of the project not in it already. Under a hard limit the
    /// whole drop is refused when they do not all fit, so a carried choice never lands half (the server would refuse the
    /// rest one by one).
    static func dropDecision(
        draggedIDs: [Uuid],
        into status: ProjectStatus,
        projectItems: [WorkItem],
        types: [ProjectType]
    ) -> BoardDropDecision {
        let byID = Dictionary(projectItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<Uuid>()
        let incoming = draggedIDs.filter { id in
            guard seen.insert(id).inserted, let item = byID[id] else { return false }
            return item.statusId != status.id
        }
        guard !incoming.isEmpty else { return .nothing }
        let count = WipMeter.cards(in: projectItems, statusID: status.id, types: types)
        if let meter = WipMeter(count: count, limit: status.wipLimit, mode: status.wipMode), meter.refuses {
            let containers = Set(types.filter(\.contains).map(\.id))
            let counted = incoming.filter { id in
                guard let typeID = byID[id]?.typeId else { return true }
                return !containers.contains(typeID)
            }.count
            if counted > meter.placesLeft { return .refused(placesLeft: meter.placesLeft) }
        }
        return .move(incoming)
    }

    /// Whether a column under a refusing limit turns `ids` away: the one rule a drop, the Board's status menu and the
    /// List's status menu all follow (D-396, IPD-10).
    static func refuses(
        _ ids: [Uuid], into status: ProjectStatus, projectItems: [WorkItem], types: [ProjectType]
    ) -> Bool {
        if case .refused = dropDecision(draggedIDs: ids, into: status, projectItems: projectItems, types: types) {
            return true
        }
        return false
    }

    /// What is chosen on the Board is what it draws (D-416): the chosen items the view's filter keeps, outside folded
    /// columns, in drawn order. A choice left from another screen, or a card filtered away or folded, is neither counted
    /// nor acted on.
    static func chosenOnBoard(chosen: Set<Uuid>, drawn: [WorkItem], isFolded: (Uuid?) -> Bool) -> [Uuid] {
        guard !chosen.isEmpty else { return [] }
        return drawn.filter { chosen.contains($0.id) && !isFolded($0.statusId) }.map(\.id)
    }

    /// The cards a drag of `itemID` carries: every chosen card when it is one of several chosen, else itself (D-416). The
    /// chosen ones go in the order they are drawn.
    static func draggedIDs(for itemID: Uuid, chosen: Set<Uuid>, drawnOrder: [Uuid]) -> [Uuid] {
        guard chosen.contains(itemID), chosen.count > 1 else { return [itemID] }
        return drawnOrder.filter { chosen.contains($0) }
    }

    /// The items a card's menu acts on: every chosen one when the card is among several chosen, else the card alone and
    /// the choice stays (D-417).
    static func menuTargets(for itemID: Uuid, chosen: Set<Uuid>) -> Set<Uuid> {
        chosen.contains(itemID) && chosen.count > 1 ? chosen : [itemID]
    }

    /// A Shift-click's cards: from the last one chosen to the clicked one within the column, both included. An anchor in
    /// another column chooses the card alone (D-416).
    static func range(in column: [Uuid], anchor: Uuid?, to target: Uuid) -> [Uuid] {
        guard let anchor, let from = column.firstIndex(of: anchor), let to = column.firstIndex(of: target) else {
            return [target]
        }
        return Array(column[min(from, to)...max(from, to)])
    }

    /// The key a folded column is kept under in the view model's folded groups.
    static func foldKey(projectID: Uuid, statusID: Uuid?) -> String {
        "board.\(projectID.value).\(statusID?.value ?? "none")"
    }

    /// Who may set a column's limit. The server lets every full member change a project's statuses; the Board offers it to
    /// the project's lead and the workspace's owners and admins, as the product asks.
    static func maySetWipLimit(userID: Uuid?, leadID: Uuid?, role: UserRole?) -> Bool {
        if role == .owner || role == .admin { return true }
        guard let userID, let leadID else { return false }
        return userID == leadID
    }
}

/// A drag's cards as text: their ids, a line each. Text needs no type of the app's own, and text dragged in from elsewhere
/// names no card of the project, so the drop finds nothing to move.
enum BoardDragPayload {
    static func encode(_ ids: [Uuid]) -> String {
        ids.map(\.value).joined(separator: "\n")
    }

    static func decode(_ text: String) -> [Uuid] {
        text.split(whereSeparator: \.isNewline).compactMap { Uuid(String($0).trimmingCharacters(in: .whitespaces)) }
    }
}

/// What a Board card shows of an item, decided once so the card and its tests read one rule (D-394, D-418).
struct WorkItemCardFacts: Equatable, Sendable {
    /// The due day's badge: red when late, amber today, neutral otherwise; `nil` with no due day.
    enum DueLook: Equatable, Sendable {
        case late
        case today
        case plain

        var tone: PurlayTone {
            switch self {
            case .late: .red
            case .today: .amber
            case .plain: .neutral
            }
        }

        /// What VoiceOver says of the due day: overdue, due today, or the day itself.
        func words(dueOn: String) -> LocalizedStringResource {
            switch self {
            case .late: ProjectsWords.overdueLabel
            case .today: ProjectsWords.dueToday
            case .plain: ProjectsWords.dueOn(WorkItemCardFormat.day(dueOn))
            }
        }
    }

    let showsPriority: Bool
    let due: DueLook?
    let estimateMinutes: Int?
    let isBlocked: Bool

    init(item: WorkItem, urgency: ProjectDateKey.DueUrgency, isBlocked: Bool) {
        showsPriority = item.priority != .none
        if let dueOn = item.dueOn, !dueOn.isEmpty {
            switch urgency {
            case .overdue: due = .late
            case .today: due = .today
            case .upcoming, .none: due = .plain
            }
        } else {
            due = nil
        }
        estimateMinutes = item.estimateMinutes.flatMap { $0 > 0 ? $0 : nil }
        self.isBlocked = isBlocked && item.state != .done
    }
}

/// How a card writes its due day and its estimate.
enum WorkItemCardFormat {
    /// A `YYYY-MM-DD` day as the person's locale writes a short day ("Dec 20"); the key is a day, not an instant, so it is
    /// read and written in GMT and never slips a day.
    static func day(_ key: String, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = ProjectDateKey.date(from: key) else { return key }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        style.locale = locale
        return date.formatted(style)
    }

    /// The words a delete question names an item by (IPD-17): its key and title, or the title alone.
    static func deleteName(_ item: WorkItem, key: String?) -> String {
        key.map { "\($0) \(item.title)" } ?? item.title
    }

    /// An estimate as hours and minutes in the locale's short units ("1h 30m").
    static func estimate(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}
