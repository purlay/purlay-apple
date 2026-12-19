import PurlayContract
import Testing

@testable import Purlay

@Suite("what the iPad's keyboard commands do where the person is")
struct KeyboardCommandTests {
    private typealias Tab = WorkspaceShell.ShellTab

    @Test("⌘N makes an item in the project on screen, on iPad and on a phone")
    func newItemInProject() throws {
        let project = try #require(Uuid("00000000-0000-4000-8000-000000000007"))
        let onIPad = WorkspaceShell.newCommand(
            in: .project(.project(project)), projectSection: .overview, chat: true, projects: true)
        let onPhone = WorkspaceShell.newCommand(
            in: .feature(.projects), projectSection: .project(project), chat: true, projects: true)
        #expect(onIPad == .workItem(project: project))
        #expect(onPhone == .workItem(project: project))
    }

    @Test("⌘N makes an item in no project on Projects' other screens")
    func newItemElsewhereInProjects() {
        for tab: Tab in [.project(.overview), .project(.myWork), .project(.noProject)] {
            #expect(
                WorkspaceShell.newCommand(in: tab, projectSection: .overview, chat: true, projects: true)
                    == .workItem(project: nil))
        }
    }

    @Test("⌘N starts a message anywhere outside Projects, and makes nothing a workspace cannot")
    func newMessage() {
        for tab: Tab in [.inbox, .topics, .saved, .search, .feature(.chat)] {
            #expect(
                WorkspaceShell.newCommand(in: tab, projectSection: .overview, chat: true, projects: true) == .message)
        }
        #expect(WorkspaceShell.newCommand(in: .inbox, projectSection: .overview, chat: false, projects: false) == nil)
        #expect(
            WorkspaceShell.newCommand(in: .feature(.projects), projectSection: .myWork, chat: true, projects: false)
                == .message)
    }

    @Test("each place has its own key, so no two shortcuts open the same place")
    func distinctKeys() {
        let keys = WorkspacePlace.allCases.map { String($0.key.character) }
        #expect(Set(keys).count == WorkspacePlace.allCases.count)
    }

    @Test("the sidebar's projects are loaded on iPad when the workspace has Projects, not on a phone")
    func sidebarLoadsProjects() {
        #expect(WorkspaceShell.listsProjectsInSidebar(regular: true, projectsAvailable: true))
        #expect(!WorkspaceShell.listsProjectsInSidebar(regular: false, projectsAvailable: true))
        #expect(!WorkspaceShell.listsProjectsInSidebar(regular: true, projectsAvailable: false))
    }
}
