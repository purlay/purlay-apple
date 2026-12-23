#if os(macOS)
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Switches between Purlay Chat and Purlay Projects inside the left sidebar when both modules are enabled.
enum ProductMode: String, CaseIterable, Hashable {
    case chat
    case projects

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right"
        case .projects: "folder.badge.gearshape"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .chat: SharedWords.chat
        case .projects: ProjectsWords.projects
        }
    }
}

struct ProductModeBar: View {
    let model: AppModel
    let returnToChat: () -> Void
    @State private var mode: ProductMode = .chat

    var body: some View {
        // Sunk into the sidebar, a step darker than it, so that only the chosen side is raised, as the cards round it are.
        PurlaySegmentedPill(ProductMode.allCases, selection: $mode, icon: \.symbol, track: Brand.navRail) { option in
            Text(option.title)
        }
        .onAppear {
            mode = model.projectsOpen ? .projects : .chat
        }
        .onChange(of: model.projectsOpen) { _, isProjects in
            let target: ProductMode = isProjects ? .projects : .chat
            if mode != target { mode = target }
        }
        .onChange(of: mode) { _, newMode in
            switch newMode {
            case .chat:
                if model.projectsOpen { returnToChat() }
            case .projects:
                if !model.projectsOpen {
                    Task { await model.openProjects() }
                }
            }
        }
        .accessibilityLabel(Text("Workspace mode"))
    }
}
#endif
