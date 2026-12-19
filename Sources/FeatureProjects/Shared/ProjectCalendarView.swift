import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A project's Calendar: its items on their days, a month or a week (D-397, D-406).
struct ProjectCalendarView: View {
    let model: AppModel
    let projectID: Uuid
    let items: [WorkItem]
    let statuses: [ProjectStatus]
    @Bindable var viewModel: ProjectsViewModel
    let availableWidth: CGFloat
    let isCompact: Bool
    let onInspect: (WorkItem) -> Void
    let onNewWorkItem: (Uuid?) -> Void

    var body: some View {
        Text(ProjectsWords.calendarMode)
    }
}
