import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// Gaps found in the quality gate of server 0.16.0, each pinned by a test.
@MainActor
@Suite("projects gate on server 0.16.0")
struct ProjectsGateTests {
    private func project(_ n: Int) -> Project {
        let now = "2026-12-10T12:00:00.000Z"
        return FakeServer.decoded(
            Project.self,
            """
            {"id":"\(idAt(41_000 + n).value)","key":"KMY","name":"Project \(n)","description":"",\
            "leadId":"\(FakeServer.userID)","startsOn":null,"dueOn":null,"archivedAt":null,"templateName":null,\
            "createdBy":"\(FakeServer.userID)","createdAt":"\(now)","updatedAt":"\(now)"}
            """)
    }

    private func item(_ n: Int, project: Uuid?) -> WorkItem {
        let now = "2026-12-10T12:00:00.000Z"
        return FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_000 + n).value)","projectId":\(project.map { "\"\($0.value)\"" } ?? "null"),\
            "typeId":null,"statusId":null,"parentId":null,"number":\(n),"title":"Item \(n)","body":"",\
            "bodyFormat":"markdown","state":"open","priority":"none","assigneeId":"\(FakeServer.userID)",\
            "startsOn":null,"dueOn":null,"estimateMinutes":null,"remainingMinutes":null,"rank":"a\(n)","depth":0,\
            "commentCount":0,"completedAt":null,\
            "createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)","createdAt":"\(now)",\
            "updatedAt":"\(now)"}
            """)
    }

    @Test("signing out forgets the person's quiet hours: the next person does not see or edit them")
    func quietHoursForgottenOnSignOut() async {
        let h = ModelHarness()
        await h.signedIn()
        #expect(await h.model.setQuietHours(from: 22 * 60, to: 7 * 60))
        await h.model.loadQuietHours()
        #expect(h.model.quietHoursLoaded)
        _ = await h.model.signOut(.thisDevice)
        #expect(h.model.quietHours == nil)
        #expect(h.model.quietHoursZone == nil)
        #expect(!h.model.quietHoursLoaded)
    }

    @Test("an item made into a full column is refused in the column's words, as a move into it is")
    func createRefusedByWipLimit() async throws {
        let p = project(1)
        let h = ModelHarness()
        h.server.edit { $0.projects = [p] }
        await h.signedIn()
        await h.model.openProjects(section: .project(p.id))
        let column = try #require(h.model.projectDetails[p.id]?.statuses.first)
        h.server.edit {
            $0.workItemCreateRefusal = (
                409,
                #"{"error":{"code":"WIP_LIMIT_REACHED","message":"x","details":{"statusId":"\#(column.id.value)","limit":2,"count":2}}}"#
            )
        }
        #expect(await h.model.createWorkItem(title: "One more", projectID: p.id, statusID: column.id) == nil)
        #expect(h.model.notices.map(\.kind).contains(.wipLimitReached(status: column.name, limit: 2)))
    }

    @Test("an item finished here shows in Done lately without reading the list again")
    func finishedItemJoinsDoneLately() async throws {
        let it = item(1, project: nil)
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        #expect(h.model.doneLatelyStatus == .loaded)
        #expect(await h.model.updateWorkItem(it, state: .done) != nil)
        #expect(h.model.doneLatelyItems.contains { $0.id == it.id })
    }

    @Test("a refused change puts back only what it changed: a later change that the server took stays")
    func revertKeepsLaterChange() async throws {
        let p = project(1)
        let it = item(1, project: p.id)
        let h = ModelHarness()
        h.server.edit {
            $0.projects = [p]
            $0.workItems = [it]
        }
        await h.signedIn()
        await h.model.openProjects(section: .project(p.id))
        let gate = Gate()
        h.server.edit { $0.workItemPatchHeld = (gate, 409, #"{"error":{"code":"WORK_ITEM_CHANGED","message":"x"}}"#) }
        let first = Task { await h.model.updateWorkItem(it, priority: .high) }
        try await Task.sleep(for: .milliseconds(50))
        let now = try #require(h.model.workItemsByProject[p.id]?.first)
        #expect(await h.model.updateWorkItem(now, title: "Renamed") != nil)
        await gate.open()
        _ = await first.value
        #expect(h.model.workItemsByProject[p.id]?.first?.title == "Renamed")
    }

    @Test("a quiet hours answer that lands after sign-out does not come back for the next person")
    func lateQuietHoursAfterSignOut() async throws {
        let h = ModelHarness()
        await h.signedIn()
        let gate = Gate()
        h.server.edit { $0.quietHoursGate = gate }
        let late = Task { await h.model.setQuietHours(from: 22 * 60, to: 7 * 60) }
        try await Task.sleep(for: .milliseconds(50))
        _ = await h.model.signOut(.thisDevice)
        await gate.open()
        _ = await late.value
        #expect(h.model.quietHours == nil)
    }

    @Test("a list that answers with the same cursor again is read once more at most, not for ever")
    func repeatedCursorStopsPaging() async throws {
        let p = project(1)
        let h = ModelHarness()
        h.server.edit {
            $0.projects = [p]
            $0.workItems = (1...3).map { item($0, project: p.id) }
            $0.workItemsPageSize = 2
            $0.workItemsStuckCursor = true
        }
        await h.signedIn()
        await h.model.reloadWorkItems(projectID: p.id)
        #expect(h.model.workItemsStatus == .loaded)
    }

    @Test("an item deleted here leaves Done lately at once")
    func deletedItemLeavesDoneLately() async throws {
        var done = item(1, project: nil)
        done.state = .done
        done.completedAt = Timestamp(Date())
        let h = ModelHarness()
        h.server.edit { $0.workItems = [done] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        #expect(h.model.doneLatelyItems.contains { $0.id == done.id })
        #expect(await h.model.deleteWorkItem(done))
        #expect(!h.model.doneLatelyItems.contains { $0.id == done.id })
    }

    @Test("setting a column's limit keeps a column someone else added since the project was read")
    func wipLimitKeepsOthersColumn() async throws {
        let p = project(1)
        let h = ModelHarness()
        h.server.edit { $0.projects = [p] }
        await h.signedIn()
        await h.model.openProjects(section: .project(p.id))
        var detail = try #require(h.model.projectDetails[p.id])
        let column = try #require(detail.statuses.first)
        let added = ProjectStatus(
            category: .`open`, glyph: .half, id: idAt(43_900), name: "QA", position: detail.statuses.count,
            tone: .teal, wipLimit: nil, wipMode: .soft)
        detail.statuses.append(added)
        h.server.edit { $0.projectDetails[p.id.value] = detail }
        #expect(await h.model.setWipLimit(projectID: p.id, statusID: column.id, limit: 3, mode: .hard))
        let kept = h.server.snapshot.projectDetails[p.id.value]?.statuses.map(\.name) ?? []
        #expect(kept.contains("QA"))
    }
}

/// Day maths on a zone whose midnight does not exist on the day DST starts (America/Santiago, 2026-09-06 00:00 -> 01:00).
@Suite("ProjectDateKey across a DST midnight")
struct ProjectDateKeyDSTTests {
    private static let zone = "America/Santiago"

    private func expectedStart(_ key: String) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: Self.zone))
        let parts = key.split(separator: "-").compactMap { Int($0) }
        let noon = try #require(
            calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)))
        return calendar.startOfDay(for: noon)
    }

    @Test("seven days back from the DST day start at the first instant of that earlier day")
    func fromDSTDay() throws {
        let start = ProjectDateKey.startOfDay(daysBefore: 6, today: "2026-09-06", timeZoneIdentifier: Self.zone)
        #expect(start == (try expectedStart("2026-08-31")))
    }

    /// A guard for the other direction.
    @Test("seven days back onto the DST day start at that day's first instant, not the evening before")
    func ontoDSTDay() throws {
        let start = ProjectDateKey.startOfDay(daysBefore: 6, today: "2026-09-12", timeZoneIdentifier: Self.zone)
        #expect(start == (try expectedStart("2026-09-06")))
    }
}

/// The item editor's pickers run in the workspace's zone: a day put into a picker and read back is the same day, also west
/// of UTC, where reading the key as UTC midnight and writing it in the device's zone shifted it a day back.
@Suite("ProjectDateKey keeps a day through a picker")
struct ProjectDateKeyPickerTests {
    @Test(
        "a day read into a picker and read back unchanged is the same day",
        arguments: ["America/Los_Angeles", "America/Santiago", "UTC", "Pacific/Kiritimati", "Asia/Kolkata"])
    func roundTrip(zoneID: String) throws {
        let zone = try #require(TimeZone(identifier: zoneID))
        for key in ["2026-12-20", "2026-09-06", "2026-03-29", "2027-01-01"] {
            let picked = try #require(ProjectDateKey.startOfDay(of: key, timeZoneIdentifier: zoneID))
            #expect(ProjectDateKey.string(from: picked, timeZone: zone) == key, "\(key) in \(zoneID)")
        }
    }

    @Test("a key that is not a day has no picker value")
    func notADay() {
        #expect(ProjectDateKey.startOfDay(of: nil, timeZoneIdentifier: "UTC") == nil)
        #expect(ProjectDateKey.startOfDay(of: "soon", timeZoneIdentifier: "UTC") == nil)
    }
}
