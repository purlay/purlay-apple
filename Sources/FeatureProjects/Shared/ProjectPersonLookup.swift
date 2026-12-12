import Foundation
import PurlayContract
import PurlayKit

/// Resolves workspace and project members from cached `AppModel` collections.
@MainActor
enum ProjectPersonLookup {
    static func allPeople(model: AppModel, projectID: Uuid? = nil) -> [User] {
        var seen: [Uuid: User] = [:]
        if let projectID, let detailPeople = model.projectDetails[projectID]?.people {
            for person in detailPeople { seen[person.id] = person }
        }
        if let overviewPeople = model.projectOverview?.people {
            for person in overviewPeople { seen[person.id] = person }
        }
        if let dashboardPeople = model.projectDashboard?.people {
            for person in dashboardPeople { seen[person.id] = person }
        }
        for person in model.workspacePeople {
            seen[person.id] = person
        }
        if let current = model.me?.user {
            seen[current.id] = User(
                avatarUrl: current.avatarUrl,
                displayName: current.displayName,
                id: current.id,
                username: current.username
            )
        }
        return seen.values.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    static func user(id: Uuid?, model: AppModel, projectID: Uuid? = nil) -> User? {
        guard let id else { return nil }
        if let current = model.me?.user, current.id == id {
            return User(
                avatarUrl: current.avatarUrl,
                displayName: current.displayName,
                id: current.id,
                username: current.username
            )
        }
        if let found = model.workspacePeople.first(where: { $0.id == id }) {
            return found
        }
        if let projectID, let found = model.projectDetails[projectID]?.people?.first(where: { $0.id == id }) {
            return found
        }
        if let found = model.projectDashboard?.people.first(where: { $0.id == id }) {
            return found
        }
        return model.projectOverview?.people?.first(where: { $0.id == id })
    }

    static func initials(for user: User) -> String {
        let trimmed = user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: " ")
        if let first = parts.first?.first, let last = parts.dropFirst().last?.first {
            return String([first, last]).uppercased()
        }
        if let first = trimmed.first {
            return String(first).uppercased()
        }
        return String(user.username.prefix(1)).uppercased()
    }
}
