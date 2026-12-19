import PurlayContract
import PurlayKit

extension AppModel {
    /// Whether the person may change work items in the open workspace: a guest reads them, and the server refuses a
    /// guest's change (its `requireWriter`). Unknown until the person is known, and nothing is offered meanwhile.
    var mayChangeWorkItems: Bool {
        guard let me, let workspace else { return false }
        let membership = me.memberships.first { $0.workspace.id == workspace.id }
        if case .guest? = membership?.access { return false }
        return true
    }
}
