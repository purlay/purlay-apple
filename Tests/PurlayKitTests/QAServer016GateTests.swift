import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// Quality gate for server 0.16.0 (qa/server-016-gate): each test pins a gap found in review and fails until it is fixed.
@MainActor
@Suite("qa: server 0.16.0 gate")
struct QAServer016GateTests {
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
}

/// Day maths on a zone whose midnight does not exist on the day DST starts (America/Santiago, 2026-09-06 00:00 -> 01:00).
@Suite("qa: ProjectDateKey across a DST midnight")
struct QAProjectDateKeyDSTTests {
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

    @Test("seven days back onto the DST day start at that day's first instant, not the evening before")
    func ontoDSTDay() throws {
        let start = ProjectDateKey.startOfDay(daysBefore: 6, today: "2026-09-12", timeZoneIdentifier: Self.zone)
        #expect(start == (try expectedStart("2026-09-06")))
    }
}
