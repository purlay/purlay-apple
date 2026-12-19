import Foundation
import PurlayContract
import PurlayKit
import Testing

@testable import FeatureProjects

@Suite("Board rules")
struct ProjectBoardRulesTests {
    private let todoID = Uuid(UUID())
    private let doingID = Uuid(UUID())
    private let taskTypeID = Uuid(UUID())
    private let stageTypeID = Uuid(UUID())

    private var types: [ProjectType] {
        [
            ProjectType(contains: false, glyph: .task, id: taskTypeID, name: "Task", position: 0),
            ProjectType(contains: true, glyph: .item, id: stageTypeID, name: "Stage", position: 1),
        ]
    }

    private func status(_ id: Uuid, limit: Int?, mode: WipMode = .soft) -> ProjectStatus {
        ProjectStatus(
            category: .open, glyph: .half, id: id, name: "Doing", position: 1, tone: .blue, wipLimit: limit,
            wipMode: mode)
    }

    private func item(
        in statusID: Uuid?,
        type: Uuid? = nil,
        priority: WorkItemPriority = .none,
        dueOn: String? = nil,
        estimate: Int? = nil,
        state: WorkItemState = .open
    ) -> WorkItem {
        let now = Timestamp(.now)
        return WorkItem(
            assigneeId: nil, body: "", bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: now,
            createdBy: nil, depth: 0, dueOn: dueOn, estimateMinutes: estimate, id: Uuid(UUID()), number: 1,
            parentId: nil, priority: priority, projectId: nil, rank: "a0", remainingMinutes: nil, startsOn: nil,
            state: state, statusId: statusID, title: "Card", typeId: type, updatedAt: now, updatedBy: nil)
    }

    // MARK: - The meter

    @Test("a status without a limit has no meter")
    func noLimitNoMeter() {
        #expect(WipMeter(count: 4, limit: nil, mode: .hard) == nil)
    }

    @Test("under a soft limit the column has room and is calm")
    func softUnder() throws {
        let meter = try #require(WipMeter(count: 2, limit: 5, mode: .soft))
        #expect(meter.level == .room)
        #expect(meter.severity == .calm)
        #expect(meter.placesLeft == 3)
        #expect(!meter.refuses)
    }

    @Test("one place short of the limit is the last place, still calm")
    func lastPlace() throws {
        let meter = try #require(WipMeter(count: 4, limit: 5, mode: .hard))
        #expect(meter.level == .last)
        #expect(meter.severity == .calm)
        #expect(meter.placesLeft == 1)
    }

    @Test("at a soft limit the column warns; at a hard one it refuses")
    func atLimit() throws {
        let soft = try #require(WipMeter(count: 5, limit: 5, mode: .soft))
        let hard = try #require(WipMeter(count: 5, limit: 5, mode: .hard))
        #expect(soft.level == .at)
        #expect(soft.severity == .warn)
        #expect(hard.level == .at)
        #expect(hard.severity == .refuse)
        #expect(hard.placesLeft == 0)
    }

    @Test("past a limit the column says by how many, amber when soft and red when hard")
    func overLimit() throws {
        let soft = try #require(WipMeter(count: 7, limit: 5, mode: .soft))
        let hard = try #require(WipMeter(count: 6, limit: 5, mode: .hard))
        #expect(soft.level == .over)
        #expect(soft.overBy == 2)
        #expect(soft.severity == .warn)
        #expect(hard.severity == .refuse)
        #expect(hard.overBy == 1)
        #expect(hard.placesLeft == 0)
    }

    @Test("a mode this client does not know is read as a warning")
    func unknownModeWarns() throws {
        let meter = try #require(WipMeter(count: 3, limit: 3, mode: .unknown("strict")))
        #expect(!meter.refuses)
        #expect(meter.severity == .warn)
    }

    @Test("the limit counts the status's items whose type holds no others, whatever is filtered")
    func countsWithoutContainers() {
        let items = [
            item(in: doingID, type: taskTypeID),
            item(in: doingID),
            item(in: doingID, type: stageTypeID),
            item(in: todoID, type: taskTypeID),
        ]
        #expect(WipMeter.cards(in: items, statusID: doingID, types: types) == 2)
    }

    // MARK: - Drops

    @Test("a card dropped on a column with room moves")
    func dropWithRoom() {
        let moving = item(in: todoID)
        let projectItems = [moving, item(in: doingID)]
        let decision = ProjectBoardRules.dropDecision(
            draggedIDs: [moving.id], into: status(doingID, limit: 2, mode: .hard), projectItems: projectItems,
            types: types)
        #expect(decision == .move([moving.id]))
    }

    @Test("a hard column at its limit refuses a card up front")
    func dropOnFullHardColumn() {
        let moving = item(in: todoID)
        let projectItems = [moving, item(in: doingID), item(in: doingID)]
        let decision = ProjectBoardRules.dropDecision(
            draggedIDs: [moving.id], into: status(doingID, limit: 2, mode: .hard), projectItems: projectItems,
            types: types)
        #expect(decision == .refused(placesLeft: 0))
    }

    @Test("a soft column at its limit still takes the card")
    func dropOnFullSoftColumn() {
        let moving = item(in: todoID)
        let projectItems = [moving, item(in: doingID), item(in: doingID)]
        let decision = ProjectBoardRules.dropDecision(
            draggedIDs: [moving.id], into: status(doingID, limit: 2, mode: .soft), projectItems: projectItems,
            types: types)
        #expect(decision == .move([moving.id]))
    }

    @Test("a status menu greys out a status whose hard limit turns the item away, and only that one")
    func menuRefusesWhatTheDropRefuses() {
        let moving = item(in: todoID)
        let projectItems = [moving, item(in: doingID), item(in: doingID)]
        #expect(
            ProjectBoardRules.refuses(
                [moving.id], into: status(doingID, limit: 2, mode: .hard), projectItems: projectItems, types: types))
        #expect(
            !ProjectBoardRules.refuses(
                [moving.id], into: status(doingID, limit: 2, mode: .soft), projectItems: projectItems, types: types))
        #expect(
            !ProjectBoardRules.refuses(
                [moving.id], into: status(todoID, limit: 1, mode: .hard), projectItems: projectItems, types: types))
    }

    @Test("carried cards that do not all fit a hard column are refused together")
    func dropTooManyOnHardColumn() {
        let first = item(in: todoID)
        let second = item(in: todoID)
        let projectItems = [first, second, item(in: doingID)]
        let decision = ProjectBoardRules.dropDecision(
            draggedIDs: [first.id, second.id], into: status(doingID, limit: 2, mode: .hard),
            projectItems: projectItems, types: types)
        #expect(decision == .refused(placesLeft: 1))
    }

    @Test("a card dropped on its own column, or naming no card of the project, moves nothing")
    func dropNothing() {
        let already = item(in: doingID)
        let target = status(doingID, limit: 1, mode: .hard)
        #expect(
            ProjectBoardRules.dropDecision(
                draggedIDs: [already.id], into: target, projectItems: [already], types: types)
                == .nothing)
        #expect(
            ProjectBoardRules.dropDecision(
                draggedIDs: [Uuid(UUID())], into: target, projectItems: [already], types: types)
                == .nothing)
    }

    @Test("a card already in a full hard column is left out of what a carried drop brings")
    func dropSkipsCardsAlreadyThere() {
        let there = item(in: doingID)
        let coming = item(in: todoID)
        let decision = ProjectBoardRules.dropDecision(
            draggedIDs: [there.id, coming.id], into: status(doingID, limit: 2, mode: .hard),
            projectItems: [there, coming], types: types)
        #expect(decision == .move([coming.id]))
    }

    // MARK: - Choosing and carrying

    @Test("a drag of a chosen card carries every chosen card in drawn order; an unchosen card goes alone")
    func carriedCards() {
        let a = Uuid(UUID())
        let b = Uuid(UUID())
        let c = Uuid(UUID())
        #expect(ProjectBoardRules.draggedIDs(for: b, chosen: [c, b], drawnOrder: [a, b, c]) == [b, c])
        #expect(ProjectBoardRules.draggedIDs(for: a, chosen: [c, b], drawnOrder: [a, b, c]) == [a])
        #expect(ProjectBoardRules.draggedIDs(for: b, chosen: [b], drawnOrder: [a, b, c]) == [b])
    }

    @Test("what is chosen on the Board is what it draws: not filtered away, not folded, not from another screen")
    func chosenOnBoard() {
        let drawnTodo = item(in: todoID)
        let drawnDoing = item(in: doingID)
        let elsewhere = Uuid(UUID())
        let chosen: Set<Uuid> = [drawnTodo.id, drawnDoing.id, elsewhere]
        let all = ProjectBoardRules.chosenOnBoard(chosen: chosen, drawn: [drawnTodo, drawnDoing]) { _ in false }
        #expect(all == [drawnTodo.id, drawnDoing.id])
        let foldedDoing = ProjectBoardRules.chosenOnBoard(chosen: chosen, drawn: [drawnTodo, drawnDoing]) {
            $0 == doingID
        }
        #expect(foldedDoing == [drawnTodo.id])
        #expect(ProjectBoardRules.chosenOnBoard(chosen: [elsewhere], drawn: [drawnTodo]) { _ in false }.isEmpty)
    }

    @Test("a card's menu acts on the choice only when the card is one of several chosen")
    func menuTargets() {
        let a = Uuid(UUID())
        let b = Uuid(UUID())
        #expect(ProjectBoardRules.menuTargets(for: a, chosen: [a, b]) == [a, b])
        #expect(ProjectBoardRules.menuTargets(for: a, chosen: [b]) == [a])
        #expect(ProjectBoardRules.menuTargets(for: a, chosen: [a]) == [a])
    }

    @Test("Shift chooses from the anchor to the card within the column, either way; elsewhere the card alone")
    func shiftRange() {
        let ids = (0..<4).map { _ in Uuid(UUID()) }
        #expect(ProjectBoardRules.range(in: ids, anchor: ids[1], to: ids[3]) == Array(ids[1...3]))
        #expect(ProjectBoardRules.range(in: ids, anchor: ids[3], to: ids[0]) == ids)
        #expect(ProjectBoardRules.range(in: ids, anchor: Uuid(UUID()), to: ids[2]) == [ids[2]])
        #expect(ProjectBoardRules.range(in: ids, anchor: nil, to: ids[2]) == [ids[2]])
    }

    @Test("a drag's text round-trips its ids and ignores text that names none")
    func payload() {
        let ids = [Uuid(UUID()), Uuid(UUID())]
        #expect(BoardDragPayload.decode(BoardDragPayload.encode(ids)) == ids)
        #expect(BoardDragPayload.decode("hello\nworld").isEmpty)
    }

    @Test("each column folds under its own key")
    func foldKey() {
        let project = Uuid(UUID())
        #expect(
            ProjectBoardRules.foldKey(projectID: project, statusID: todoID) == "board.\(project.value).\(todoID.value)")
        #expect(ProjectBoardRules.foldKey(projectID: project, statusID: nil) == "board.\(project.value).none")
    }

    @Test("the lead, an owner and an admin may set a limit; another member may not")
    func whoMaySetLimit() {
        let me = Uuid(UUID())
        let lead = Uuid(UUID())
        #expect(ProjectBoardRules.maySetWipLimit(userID: me, leadID: me, role: .member))
        #expect(ProjectBoardRules.maySetWipLimit(userID: me, leadID: lead, role: .admin))
        #expect(ProjectBoardRules.maySetWipLimit(userID: me, leadID: nil, role: .owner))
        #expect(!ProjectBoardRules.maySetWipLimit(userID: me, leadID: lead, role: .member))
        #expect(!ProjectBoardRules.maySetWipLimit(userID: nil, leadID: nil, role: nil))
    }

    // MARK: - A card's badges

    @Test("every priority but none is a badge")
    func priorityBadge() {
        for priority in [WorkItemPriority.low, .medium, .high, .urgent] {
            #expect(
                WorkItemCardFacts(item: item(in: todoID, priority: priority), urgency: .none, isBlocked: false)
                    .showsPriority)
        }
        #expect(!WorkItemCardFacts(item: item(in: todoID), urgency: .none, isBlocked: false).showsPriority)
    }

    @Test("the due day is red when late, amber today, plain otherwise, and absent without one")
    func dueBadge() {
        let dated = item(in: todoID, dueOn: "2026-12-19")
        #expect(WorkItemCardFacts(item: dated, urgency: .overdue, isBlocked: false).due == .late)
        #expect(WorkItemCardFacts(item: dated, urgency: .today, isBlocked: false).due == .today)
        #expect(WorkItemCardFacts(item: dated, urgency: .upcoming, isBlocked: false).due == .plain)
        #expect(WorkItemCardFacts(item: dated, urgency: .none, isBlocked: false).due == .plain)
        #expect(WorkItemCardFacts(item: item(in: todoID), urgency: .none, isBlocked: false).due == nil)
        #expect(WorkItemCardFacts.DueLook.late.tone == .red)
        #expect(WorkItemCardFacts.DueLook.today.tone == .amber)
        #expect(WorkItemCardFacts.DueLook.plain.tone == .neutral)
    }

    @Test("an estimate shows when it is more than nothing")
    func estimate() {
        #expect(
            WorkItemCardFacts(item: item(in: todoID, estimate: 90), urgency: .none, isBlocked: false).estimateMinutes
                == 90)
        #expect(
            WorkItemCardFacts(item: item(in: todoID, estimate: 0), urgency: .none, isBlocked: false).estimateMinutes
                == nil)
        #expect(WorkItemCardFacts(item: item(in: todoID), urgency: .none, isBlocked: false).estimateMinutes == nil)
    }

    @Test("Blocked shows on an open item that waits on another, never on a finished one")
    func blockedChip() {
        #expect(WorkItemCardFacts(item: item(in: todoID), urgency: .none, isBlocked: true).isBlocked)
        #expect(!WorkItemCardFacts(item: item(in: todoID, state: .done), urgency: .none, isBlocked: true).isBlocked)
        #expect(!WorkItemCardFacts(item: item(in: todoID), urgency: .none, isBlocked: false).isBlocked)
    }

    @Test("a due day is written as the day it names in every time zone")
    func dueDayText() {
        let text = WorkItemCardFormat.day("2026-12-20", locale: Locale(identifier: "en_US"))
        #expect(text == "Dec 20")
        #expect(WorkItemCardFormat.day("not a day") == "not a day")
    }
}
