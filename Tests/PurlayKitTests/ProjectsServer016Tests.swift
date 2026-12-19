import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// What server 0.16.0 added to Projects, as the engine speaks it: start days, WIP limits and their refusal, Done lately,
/// a project read past one page, and an older server's statuses without WIP fields.
@MainActor
@Suite("projects on server 0.16.0")
struct ProjectsServer016Tests {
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

    private func item(_ n: Int, project: Uuid?, state: String = "open", completedAt: String? = nil) -> WorkItem {
        let now = "2026-12-10T12:00:00.000Z"
        return FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_000 + n).value)","projectId":\(project.map { "\"\($0.value)\"" } ?? "null"),\
            "typeId":null,"statusId":null,"parentId":null,"number":\(n),"title":"Item \(n)","body":"",\
            "bodyFormat":"markdown","state":"\(state)","priority":"none","assigneeId":"\(FakeServer.userID)",\
            "startsOn":null,"dueOn":null,"estimateMinutes":null,"remainingMinutes":null,"rank":"a\(n)","depth":0,\
            "commentCount":0,"completedAt":\(completedAt.map { "\"\($0)\"" } ?? "null"),\
            "createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)","createdAt":"\(now)",\
            "updatedAt":"\(now)"}
            """)
    }

    private func opened(projects: [Project] = [], items: [WorkItem] = []) async -> ModelHarness {
        let h = ModelHarness()
        h.server.edit {
            $0.projects = projects
            $0.workItems = items
        }
        await h.signedIn()
        return h
    }

    @Test("an item is made with its start day as well as its due day")
    func startDay() async throws {
        let p = project(1)
        let h = await opened(projects: [p])
        await h.model.openProjects(section: .project(p.id))
        let made = try #require(
            await h.model.createWorkItem(title: "Plan", projectID: p.id, startsOn: "2026-12-14", dueOn: "2026-12-18"))
        #expect(made.startsOn == "2026-12-14" && made.dueOn == "2026-12-18")
        let sent = try #require(h.server.requests.last { $0.method == "POST" && $0.url.path.hasSuffix("/work-items") })
        let body = try #require(sent.body.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body["startsOn"] as? String == "2026-12-14")
    }

    @Test("a WIP limit is set on one column and the project's other statuses are sent as they were")
    func setsWipLimit() async throws {
        let p = project(1)
        let h = await opened(projects: [p])
        await h.model.openProjects(section: .project(p.id))
        let before = try #require(h.model.projectDetails[p.id]?.statuses)
        h.server.edit { $0.projectDetails[p.id.value] = h.model.projectDetails[p.id] }
        let column = try #require(before.first { $0.category == .`open` })
        #expect(await h.model.setWipLimit(projectID: p.id, statusID: column.id, limit: 3, mode: .hard))
        let after = try #require(h.model.projectDetails[p.id]?.statuses)
        #expect(after.count == before.count)
        #expect(after.first { $0.id == column.id }?.wipLimit == 3)
        #expect(after.first { $0.id == column.id }?.wipMode == .hard)
        #expect(after.filter { $0.id != column.id }.allSatisfy { $0.wipLimit == nil })
        #expect(await !h.model.setWipLimit(projectID: p.id, statusID: column.id, limit: 100, mode: .soft))
    }

    @Test("a column's limit the server does not save is said as the limit, not as an item")
    func wipLimitFailure() async throws {
        let p = project(1)
        let h = await opened(projects: [p])
        await h.model.openProjects(section: .project(p.id))
        let before = try #require(h.model.projectDetails[p.id]?.statuses)
        h.server.edit { $0.projectDetails.removeValue(forKey: p.id.value) }
        let column = try #require(before.first)
        #expect(await !h.model.setWipLimit(projectID: p.id, statusID: column.id, limit: 3, mode: .hard))
        #expect(h.model.projectDetails[p.id]?.statuses == before)
        #expect(h.model.notices.map(\.kind).contains(.wipLimitFailed))
        #expect(!h.model.notices.map(\.kind).contains(.projectFailed))
    }

    @Test("a move a full column refuses is put back and said with the column's name and limit")
    func wipRefusal() async throws {
        let p = project(1)
        let it = item(1, project: p.id)
        let h = await opened(projects: [p], items: [it])
        await h.model.openProjects(section: .project(p.id))
        let column = try #require(h.model.projectDetails[p.id]?.statuses.first)
        h.server.edit {
            $0.workItemRefusal = (
                409,
                #"{"error":{"code":"WIP_LIMIT_REACHED","message":"x","details":{"statusId":"\#(column.id.value)","limit":2,"count":2}}}"#
            )
        }
        #expect(await h.model.updateWorkItem(it, statusID: column.id) == nil)
        #expect(h.model.workItemsByProject[p.id]?.first?.statusId == nil)
        #expect(h.model.notices.map(\.kind).contains(.wipLimitReached(status: column.name, limit: 2)))
    }

    @Test("finishing an item blocked by open work is refused in words the person can act on")
    func blockedRefusal() async throws {
        let p = project(1)
        let it = item(1, project: p.id)
        let h = await opened(projects: [p], items: [it])
        await h.model.openProjects(section: .project(p.id))
        h.server.edit {
            $0.workItemRefusal = (409, #"{"error":{"code":"BLOCKED_BY_OPEN_ITEM","message":"x","details":{}}}"#)
        }
        #expect(await h.model.updateWorkItem(it, state: .done) == nil)
        #expect(h.model.notices.map(\.kind).contains(.blockedByOpenItem))
    }

    @Test("Done lately reads what the person finished, newest first")
    func doneLately() async throws {
        let older = item(1, project: nil, state: "done", completedAt: "2026-12-15T09:00:00.000Z")
        let newer = item(2, project: nil, state: "done", completedAt: "2026-12-17T09:00:00.000Z")
        let open = item(3, project: nil)
        let h = await opened(items: [older, newer, open])
        await h.model.openProjects(section: .myWork)
        #expect(h.model.doneLatelyStatus == .loaded)
        #expect(h.model.doneLatelyItems.map(\.id) == [newer.id, older.id])
        // My work's open items are read at the same time: find the read of what was finished, in whichever order.
        let reads = h.server.requests.filter { $0.url.path.hasSuffix("/my-work") }.map {
            URLComponents(url: $0.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        }
        let done = try #require(reads.first { $0.contains { $0.name == "state" && $0.value == "done" } })
        #expect(done.contains { $0.name == "completed_from" })
    }

    @Test("a project's items are read page after page, and a project past 1 000 says it was cut")
    func pages() async throws {
        let p = project(1)
        let items = (1...230).map { item($0, project: p.id) }
        let h = await opened(projects: [p], items: items)
        h.server.edit { $0.workItemsPageSize = 100 }
        await h.model.openProjects(section: .project(p.id))
        #expect(h.model.workItemsByProject[p.id]?.count == 230)
        #expect(!h.model.workItemsTruncated)

        let many = (1...1_050).map { item($0, project: p.id) }
        h.server.edit { $0.workItems = many }
        await h.model.reloadWorkItems(projectID: p.id)
        #expect(h.model.workItemsByProject[p.id]?.count == AppModel.workItemsReadLimit)
        #expect(h.model.workItemsTruncated)
    }

    @Test("an older server's status without WIP fields reads as a column with no limit")
    func olderStatus() throws {
        let status = FakeServer.decoded(
            ProjectStatus.self,
            #"{"id":"\#(idAt(1).value)","name":"Doing","position":0,"category":"open","tone":"teal","glyph":"half"}"#)
        #expect(status.wipLimit == nil && status.wipMode == .soft && status.tone == .teal)
    }
}

/// Quiet hours live on the server (D-234): set, read back, removed; equal ends refused before they are sent.
@MainActor
@Suite("quiet hours")
struct QuietHoursTests {
    @Test("quiet hours are saved on the server and taken away with nil; equal ends are refused in words")
    func quietHours() async throws {
        let h = ModelHarness()
        await h.signedIn()
        #expect(await h.model.setQuietHours(from: 22 * 60, to: 7 * 60))
        #expect(h.model.quietHours?.from == 22 * 60 && h.model.quietHours?.days == Array(0...6))
        let put = try #require(h.server.requests.last { $0.method == "PUT" && $0.url.path == "/api/me/quiet-hours" })
        #expect(put.body.map { String(decoding: $0, as: UTF8.self).contains("\"from\":1320") } == true)
        #expect(await !h.model.setQuietHours(from: 60, to: 60))
        #expect(h.model.notices.map(\.kind).contains(.quietHoursFailed))
        #expect(await h.model.setQuietHours(from: nil, to: nil))
        #expect(h.model.quietHours == nil)
    }
}
