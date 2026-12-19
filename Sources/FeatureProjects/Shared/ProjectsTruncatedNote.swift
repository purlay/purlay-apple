import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A quiet line under a project's or No project's screen when the read stopped at the limit (UX §13).
struct ProjectsTruncatedNote: View {
    var body: some View {
        Text(ProjectsWords.showingFirstItems(AppModel.workItemsReadLimit))
            .font(.caption)
            .foregroundStyle(Brand.inkSubtle)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension WorkItemSortContext {
    /// The sort's side data for a List: each status's place in the project's order and each assignee's name.
    @MainActor
    static func make(items: [WorkItem], statuses: [ProjectStatus], model: AppModel) -> WorkItemSortContext {
        var statusOrder: [Uuid: Int] = [:]
        for (index, status) in statuses.enumerated() {
            statusOrder[status.id] = index
        }
        var assigneeNames: [Uuid: String] = [:]
        for item in items {
            guard let assigneeID = item.assigneeId, assigneeNames[assigneeID] == nil,
                let user = ProjectPersonLookup.user(id: assigneeID, model: model, projectID: item.projectId)
            else { continue }
            assigneeNames[assigneeID] = user.displayName
        }
        return WorkItemSortContext(statusOrder: statusOrder, assigneeNames: assigneeNames)
    }
}
