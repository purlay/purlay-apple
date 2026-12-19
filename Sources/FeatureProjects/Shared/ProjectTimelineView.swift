import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A project's Timeline: its items on their days under a scale (D-397, D-398, D-407, D-408, D-412).
struct ProjectTimelineView: View {
    let model: AppModel
    let projectID: Uuid
    let items: [WorkItem]
    let statuses: [ProjectStatus]
    @Bindable var viewModel: ProjectsViewModel
    let availableWidth: CGFloat
    let isCompact: Bool
    let onInspect: (WorkItem) -> Void

    var body: some View {
        Text(ProjectsWords.timelineMode)
    }
}
