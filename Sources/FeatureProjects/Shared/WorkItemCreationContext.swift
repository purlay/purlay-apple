import Foundation
import PurlayContract

/// Identifiable launch payload for presenting `CreateWorkItemSheet` with a preselected project and status.
struct WorkItemCreationContext: Identifiable, Equatable {
    let id = UUID()
    let projectID: Uuid?
    let statusID: Uuid?

    init(projectID: Uuid?, statusID: Uuid? = nil) {
        self.projectID = projectID
        self.statusID = statusID
    }
}
