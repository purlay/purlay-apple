import Foundation
import PurlayContract
import PurlayKit
import PurlayModuleAPI
import Testing

@testable import Purlay

@Suite("the tab a workspace switch keeps")
struct ShellTabTests {
    private typealias Tab = WorkspaceShell.ShellTab

    @Test("a phone keeps the tab in front when the new workspace has it")
    func keeps() {
        for tab: Tab in [.feature(.chat), .inbox, .saved, .search, .feature(.projects)] {
            #expect(WorkspaceShell.tab(keeping: tab, available: [.chat, .projects], regular: false) == tab)
        }
    }

    @Test("a tab the new workspace has not goes to Chat, on iPad to its Inbox")
    func fallsBackToChat() {
        #expect(WorkspaceShell.tab(keeping: .feature(.projects), available: [.chat], regular: false) == .feature(.chat))
        #expect(WorkspaceShell.tab(keeping: .project(.overview), available: [.chat], regular: true) == .inbox)
        #expect(WorkspaceShell.tab(keeping: nil, available: [.chat, .projects], regular: false) == .feature(.chat))
    }

    @Test("while the new workspace loads, Projects stands in for Chat only until Chat arrives")
    func chatArrivesLate() {
        let wanted = Tab.feature(.chat)
        let whileLoading = WorkspaceShell.tab(keeping: wanted, available: [.projects], regular: false)
        #expect(whileLoading == .feature(.projects))
        #expect(WorkspaceShell.tab(keeping: wanted, available: [.chat, .projects], regular: false) == wanted)
    }

    @Test("a channel or a project of the old workspace is not carried to the new one")
    func carried() throws {
        let channel = try #require(Uuid("00000000-0000-4000-8000-000000000001"))
        #expect(WorkspaceShell.carriedAcrossSwitch(.channel(channel)) == .inbox)
        #expect(WorkspaceShell.carriedAcrossSwitch(.project(.project(channel))) == .project(.overview))
        #expect(WorkspaceShell.carriedAcrossSwitch(.project(.myWork)) == .project(.myWork))
        #expect(WorkspaceShell.carriedAcrossSwitch(.saved) == .saved)
    }
}

@Suite("the Projects section the phone's drawer marks as open")
struct DrawerSelectionTests {
    @Test("the section on screen is marked while Projects is the tab in front")
    func marksOpenSection() {
        let project = ProjectSection.project(Uuid(UUID()))
        for section in [ProjectSection.overview, .myWork, .noProject, project] {
            #expect(WorkspaceShell.drawerSelection(tab: .feature(.projects), projectSection: section) == section)
        }
    }

    @Test("nothing is marked while another tab is in front, so a project left behind does not read as open")
    func marksNothingElsewhere() {
        let project = ProjectSection.project(Uuid(UUID()))
        for tab: WorkspaceShell.ShellTab? in [.feature(.chat), .inbox, .saved, .search, nil] {
            #expect(WorkspaceShell.drawerSelection(tab: tab, projectSection: project) == nil)
        }
    }
}
