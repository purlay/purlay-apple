import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// The projects module (0.10.2): workspace projects, work items, My Work buckets, overview, and cross-source search.
@MainActor
@Suite("projects")
struct ProjectsTests {
    private func sampleProject(_ n: Int, archived: Bool = false) -> Project {
        let now = "2026-11-10T12:00:00.000Z"
        return FakeServer.decoded(
            Project.self,
            """
            {"id":"\(idAt(41_000 + n).value)","key":"PRJ\(n)","name":"Project \(n)","description":"",\
            "leadId":"\(FakeServer.userID)","startsOn":null,"dueOn":null,\
            "archivedAt":\(archived ? "\"\(now)\"" : "null"),"templateName":null,\
            "createdBy":"\(FakeServer.userID)","createdAt":"\(now)","updatedAt":"\(now)"}
            """)
    }

    private func sampleItem(
        _ n: Int,
        project: Uuid? = nil,
        state: String = "open",
        assignee: String? = nil,
        priority: String = "none"
    ) -> WorkItem {
        let now = "2026-11-10T12:00:00.000Z"
        return FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_000 + n).value)","projectId":\(project.map { "\"\($0.value)\"" } ?? "null"),\
            "typeId":null,"statusId":null,"parentId":null,"number":\(n),"title":"Item \(n)","body":"",\
            "bodyFormat":"markdown","state":"\(state)","priority":"\(priority)",\
            "assigneeId":\(assignee.map { "\"\($0)\"" } ?? "null"),"startsOn":null,"dueOn":null,\
            "estimateMinutes":null,"remainingMinutes":null,"rank":"a0","depth":0,"commentCount":0,\
            "completedAt":null,"createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)",\
            "createdAt":"\(now)","updatedAt":"\(now)"}
            """)
    }

    private func opened(
        projects: [Project] = [],
        workItems: [WorkItem] = [],
        modules: [String] = ["chat", "projects"]
    ) async -> ModelHarness {
        let h = ModelHarness()
        h.server.edit {
            $0.projects = projects
            $0.workItems = workItems
            $0.modules = modules
        }
        await h.signedIn()
        return h
    }

    @Test("projects module availability follows server and workspace grants")
    func offered() async {
        #expect(await opened().model.hasModule(.projects))
        #expect(await opened().model.projectsAvailable)
        #expect(await !opened(modules: ["chat"]).model.projectsAvailable)
    }

    @Test("opening projects loads projects and overview")
    func opens() async {
        let active = sampleProject(1)
        let archived = sampleProject(2, archived: true)
        let h = await opened(projects: [active, archived], workItems: [sampleItem(1, project: active.id)])
        await h.model.openProjects(section: .overview)
        #expect(h.model.projectsOpen && !h.model.inboxOpen && !h.model.unresolvedOpen)
        #expect(h.model.activeProjects.map(\.name) == ["Project 1"])
        #expect(h.model.archivedProjects.map(\.name) == ["Project 2"])
        #expect(h.model.projectOverview?.rows.count == 2)
        #expect(h.model.projectDashboard != nil)
    }

    @Test("failed projects read keeps failed status")
    func failed() async {
        let h = await opened(projects: [sampleProject(1)])
        h.server.edit { $0.projectsStatus = 500 }
        await h.model.openProjects()
        #expect(h.model.projectsStatus == .failed)
    }

    @Test("creating, updating, and deleting a project updates state and overview")
    func projectCRUD() async throws {
        let h = await opened()
        await h.model.openProjects()
        let created = try #require(await h.model.createProject(name: "  Mobile Launch  ", key: "mob"))
        #expect(created.name == "Mobile Launch")
        #expect(h.model.activeProjects.contains { $0.id == created.id })

        let updated = try #require(await h.model.updateProject(created.id, name: "Launch Q4", archived: true))
        #expect(updated.name == "Launch Q4")
        #expect(h.model.archivedProjects.contains { $0.id == created.id })

        #expect(await h.model.deleteProject(created.id))
        #expect(!h.model.projects.contains { $0.id == created.id })
        #expect(await h.model.createProject(name: "   ", key: nil) == nil)
    }

    @Test("creating, updating with optimistic rollback on error, and deleting a work item")
    func workItemCRUDAndRollback() async throws {
        let proj = sampleProject(1)
        let h = await opened(projects: [proj], workItems: [sampleItem(1, project: proj.id)])
        await h.model.openProjects(section: .project(proj.id))

        let created = try #require(
            await h.model.createWorkItem(
                title: "  Ship Design  ", body: "Ready", projectID: proj.id, priority: .high))
        #expect(created.title == "Ship Design")
        #expect(h.model.workItemsByProject[proj.id]?.first?.id == created.id)
        #expect(await h.model.createWorkItem(title: "   ", projectID: proj.id) == nil)
        #expect(await h.model.createWorkItem(title: String(repeating: "a", count: 201), projectID: proj.id) == nil)

        let updated = try #require(
            await h.model.updateWorkItem(created, state: .done, priority: .urgent))
        #expect(updated.state == .done && updated.priority == .urgent)

        h.server.edit { $0.projectsStatus = 500 }
        let rolledBack = await h.model.updateWorkItem(updated, title: "Broken Rename")
        #expect(rolledBack == nil)
        #expect(h.model.workItemsByProject[proj.id]?.first(where: { $0.id == created.id })?.title == "Ship Design")

        h.server.edit { $0.projectsStatus = 200 }
        #expect(await h.model.deleteWorkItem(updated))
        #expect(h.model.workItemsByProject[proj.id]?.contains { $0.id == created.id } == false)
    }

    @Test("My Work loads assigned items and updates bucket placements")
    func myWorkPlacements() async throws {
        let item = sampleItem(1, assignee: FakeServer.userID)
        let h = await opened(workItems: [item])
        await h.model.openProjects(section: .myWork)
        #expect(h.model.myWorkItems.map(\.id) == [item.id])

        #expect(await h.model.placeMyWorkItem(item, in: .today))
        #expect(h.model.myWorkPlacements[item.id.value]?.section == .today)
        #expect(h.server.snapshot.myWorkPlacements[item.id.value]?.section == .today)

        await h.model.placeMyWorkItems([item], in: .later)
        #expect(h.model.myWorkPlacements[item.id.value]?.section == .later)

        await h.model.placeMyWorkItem(item, in: .toPlan)
        #expect(h.model.myWorkPlacements[item.id.value] == nil)
    }

    @Test("a refused My Work placement reports failure and leaves the placement where it was")
    func refusedMyWorkPlacement() async throws {
        let item = sampleItem(1, assignee: FakeServer.userID)
        let h = await opened(workItems: [item])
        await h.model.openProjects(section: .myWork)
        #expect(await h.model.placeMyWorkItem(item, in: .today))

        h.server.edit { $0.projectsStatus = 500 }
        #expect(await h.model.placeMyWorkItem(item, in: .later) == false)
        #expect(h.model.myWorkPlacements[item.id.value]?.section == .today)
        #expect(await h.model.placeMyWorkItem(item, in: .toPlan) == false)
        #expect(h.model.myWorkPlacements[item.id.value]?.section == .today)
    }

    @Test("finding across sources returns searchWorkItems and clearing projects resets state")
    func searchAndClear() async throws {
        let proj = sampleProject(1)
        let item = sampleItem(1, project: proj.id)
        let h = await opened(projects: [proj], workItems: [item])
        await h.model.openProjects(section: .project(proj.id))
        await h.model.search("Item 1")
        #expect(h.model.searchWorkItems.map(\.id) == [item.id])
        await h.model.search(proj.name)
        #expect(!h.model.searchWorkItems.contains { $0.id == proj.id }, "a project is not an item")
        await h.model.search("Item 1")

        await h.model.openWorkItem(id: item.id)
        #expect(h.model.selectedWorkItem?.id == item.id)

        h.model.clearProjects()
        #expect(!h.model.projectsOpen)
        #expect(h.model.projects.isEmpty)
        #expect(h.model.selectedWorkItem == nil)
        #expect(h.model.myWorkItems.isEmpty)
    }

    @Test("WorkItemReferenceParser finds valid PROJECT-123 tokens")
    func referenceParser() {
        let hits = WorkItemReferenceParser.references(
            in: "See PRJ-12 and CORE-4 for context, ignore a-1 or AB-0.")
        #expect(hits.map(\.display) == ["PRJ-12", "CORE-4"])
    }
}
