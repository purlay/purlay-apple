import Foundation
import PurlayContract

/// Identifiable presentation wrapper for opening a work item in a sheet without retroactive `Identifiable` conformance.
struct WorkItemSelection: Identifiable, Equatable {
    let id: Uuid
    let item: WorkItem

    init(_ item: WorkItem) {
        self.id = item.id
        self.item = item
    }
}
