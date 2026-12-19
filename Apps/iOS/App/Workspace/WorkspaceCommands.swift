import PurlayContract
import PurlayWords
import SwiftUI

/// What ⌘N makes where the person is: an item in Projects (in the project on screen, if one is), a message anywhere else,
/// as the Mac's File menu and the web's `C` key do.
enum NewCommand: Equatable {
    case message
    case workItem(project: Uuid?)

    var title: LocalizedStringResource {
        switch self {
        case .message: Words.newMessage
        case .workItem: ProjectsWords.newWorkItem
        }
    }
}

/// The places a hardware keyboard goes to, in the order the shortcuts number them.
enum WorkspacePlace: CaseIterable {
    case inbox, openQuestions, projects, saved, search

    var title: LocalizedStringResource {
        switch self {
        case .inbox: SharedWords.inbox
        case .openQuestions: Words.openQuestions
        case .projects: ProjectsWords.projects
        case .saved: SharedWords.saved
        case .search: SharedWords.search
        }
    }

    /// ⌘1 to ⌘4 for the places, and ⌘K for Search, as on the web and the Mac.
    var key: KeyEquivalent {
        switch self {
        case .inbox: "1"
        case .openQuestions: "2"
        case .projects: "3"
        case .saved: "4"
        case .search: "k"
        }
    }
}

/// What the workspace in front can be asked to do from the keyboard. The shell publishes it for its scene; absent (signed
/// out, no workspace yet), the menu's items are disabled.
struct WorkspaceCommandActions {
    let newCommand: NewCommand?
    let canCreateProject: Bool
    let places: [WorkspacePlace]
    let makeNew: @MainActor (NewCommand) -> Void
    let createProject: @MainActor () -> Void
    let open: @MainActor (WorkspacePlace) -> Void
}

extension FocusedValues {
    @Entry var workspaceCommands: WorkspaceCommandActions?
}

/// The iPad's menu bar and the list a held ⌘ shows: real menu items with titles, so each shortcut can be found and read.
struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspaceCommands) private var actions

    var body: some Commands {
        // After the system's items, not instead of them: the app has more than one window, and New Window stays.
        CommandGroup(after: .newItem) {
            let command = actions?.newCommand
            Button {
                if let command { actions?.makeNew(command) }
            } label: {
                Text((command ?? .message).title)
            }
            .keyboardShortcut("n")
            .disabled(command == nil)

            if actions?.canCreateProject == true {
                Button {
                    actions?.createProject()
                } label: {
                    Text(ProjectsWords.newProject)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }
        CommandGroup(before: .sidebar) {
            ForEach(WorkspacePlace.allCases, id: \.self) { place in
                if actions == nil || actions?.places.contains(place) == true {
                    Button {
                        actions?.open(place)
                    } label: {
                        Text(place.title)
                    }
                    .keyboardShortcut(place.key)
                    .disabled(actions == nil)
                }
            }
            Divider()
        }
    }
}
