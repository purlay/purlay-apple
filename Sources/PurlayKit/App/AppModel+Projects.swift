import Foundation
import PurlayContract

extension AppModel {
    // MARK: The projects module (server 0.16.0)

    public var projectsAvailable: Bool { hasModule(.projects) }

    public var activeProjects: [Project] {
        projects.filter { $0.archivedAt == nil }
    }

    public var archivedProjects: [Project] {
        projects.filter { $0.archivedAt != nil }
    }

    public var workspaceTimeZone: String {
        projectDashboard?.zone ?? me?.profile.timeZone ?? TimeZone.current.identifier
    }

    public var projectsTodayKey: String {
        projectDashboard?.today ?? ProjectDateKey.todayString(timeZoneIdentifier: workspaceTimeZone)
    }

    public func openProjects(section: ProjectSection? = nil) async {
        guard projectsAvailable else { return }
        navigationGeneration += 1
        closePages(except: .projects)
        projectsOpen = true
        if let section { projectSection = section }
        closeThread()
        await reloadProjectsData(for: projectSection)
    }

    public func selectProjectSection(_ section: ProjectSection) async {
        guard projectsAvailable else { return }
        projectsOpen = true
        projectSection = section
        await reloadProjectsData(for: section)
    }

    public func reloadProjectsData(for section: ProjectSection? = nil) async {
        let target = section ?? projectSection
        async let projectsTask: Void = reloadProjects()
        async let overviewTask: Void = reloadProjectOverview()
        switch target {
        case .overview:
            async let dashboardTask: Void = reloadProjectDashboard()
            _ = await (projectsTask, overviewTask, dashboardTask)
        case .myWork:
            async let myWorkTask: Void = reloadMyWork()
            async let doneTask: Void = reloadDoneLately()
            _ = await (projectsTask, overviewTask, myWorkTask, doneTask)
        case .noProject:
            async let itemsTask: Void = reloadWorkItems(projectID: nil)
            _ = await (projectsTask, overviewTask, itemsTask)
        case .project(let projectID):
            async let detailTask: Void = loadProjectDetail(projectID)
            async let itemsTask: Void = reloadWorkItems(projectID: projectID)
            _ = await (projectsTask, overviewTask, detailTask, itemsTask)
        }
    }

    public func reloadProjects() async {
        guard let api, let workspace else { return }
        projectsGeneration += 1
        let generation = projectsGeneration
        projectsStatus = .loading
        do {
            let activePage = try await api.listProjects(
                workspaceId: workspace.id.value,
                query: ProjectQuery(archived: false, limit: ContractConstants.pageLimit.default))
            let archivedPage = try await api.listProjects(
                workspaceId: workspace.id.value,
                query: ProjectQuery(archived: true, limit: ContractConstants.pageLimit.default))
            guard generation == projectsGeneration else { return }
            projects = activePage.data + archivedPage.data
            projectsStatus = .loaded
        } catch {
            guard generation == projectsGeneration else { return }
            projectsStatus = .failed
        }
    }

    public func reloadProjectOverview() async {
        guard let api, let workspace else { return }
        do {
            projectOverview = try await api.getProjectOverview(
                workspaceId: workspace.id.value,
                query: OverviewQuery(detail: .cause, today: projectsTodayKey))
        } catch {
            if projectOverview == nil { projectOverview = nil }
        }
    }

    public func reloadProjectDashboard() async {
        guard let api, let workspace else { return }
        let zone = me?.profile.timeZone ?? TimeZone.current.identifier
        let today = ProjectDateKey.todayString(timeZoneIdentifier: zone)
        do {
            projectDashboard = try await api.getProjectDashboard(
                workspaceId: workspace.id.value,
                query: DashboardQuery(today: today, zone: zone))
        } catch {
            // Keep prior dashboard on transient failure.
        }
    }

    public func loadProjectDetail(_ projectID: Uuid) async {
        guard let api, let workspace else { return }
        do {
            let detail = try await api.getProject(workspaceId: workspace.id.value, projectId: projectID.value)
            projectDetails[projectID] = detail
        } catch {
            // Transient failures leave cached detail intact.
        }
    }

    public func reloadMyWork(state: MyWorkQuery.State? = nil) async {
        guard let api, let workspace else { return }
        myWorkGeneration += 1
        let generation = myWorkGeneration
        myWorkStatus = .loading
        do {
            let page = try await api.listMyWork(
                workspaceId: workspace.id.value,
                query: MyWorkQuery(limit: ContractConstants.pageLimit.default, state: state ?? .`open`))
            guard generation == myWorkGeneration else { return }
            myWorkItems = page.data
            myWorkPlacements = page.placements
            if let blocked = page.blocked { myWorkBlocked.merge(blocked) { _, new in new } }
            myWorkStatus = .loaded
        } catch {
            guard generation == myWorkGeneration else { return }
            myWorkStatus = .failed
        }
    }

    /// The most items a project's screen reads, page by page; past it the screen says there are more (UX §Projects).
    public static let workItemsReadLimit = 1_000

    public func reloadWorkItems(projectID: Uuid?) async {
        guard let api, let workspace else { return }
        workItemsGeneration += 1
        let generation = workItemsGeneration
        workItemsStatus = .loading
        do {
            var items: [WorkItem] = []
            var blocked: [String: BlockedBy] = [:]
            var cursor: String?
            var seenCursors: Set<String> = []
            var truncated = false
            repeat {
                let query = WorkItemQuery(
                    after: cursor,
                    limit: ContractConstants.pageLimit.max,
                    project: projectID?.value ?? "none")
                let page = try await api.listWorkItems(workspaceId: workspace.id.value, query: query)
                guard generation == workItemsGeneration else { return }
                items += page.data
                if let pageBlocked = page.blocked { blocked.merge(pageBlocked) { _, new in new } }
                cursor = page.nextCursor
                // A cursor that comes back would read the same page for ever: what was read is what there is.
                if let next = cursor, !seenCursors.insert(next).inserted { cursor = nil }
                if items.count >= Self.workItemsReadLimit {
                    truncated = cursor != nil || items.count > Self.workItemsReadLimit
                    items = Array(items.prefix(Self.workItemsReadLimit))
                    break
                }
            } while cursor != nil
            if let projectID {
                workItemsByProject[projectID] = items
            } else {
                noProjectItems = items
            }
            workItemsTruncated = truncated
            myWorkBlocked.merge(blocked) { _, new in new }
            workItemsStatus = .loaded
        } catch {
            guard generation == workItemsGeneration else { return }
            workItemsStatus = .failed
        }
    }

    /// What the person finished in the last seven days by the workspace's calendar, newest first (D-413).
    public func reloadDoneLately() async {
        guard let api, let workspace else { return }
        doneLatelyGeneration += 1
        let generation = doneLatelyGeneration
        doneLatelyStatus = .loading
        let from = doneLatelyFrom
        do {
            let page = try await api.listMyWork(
                workspaceId: workspace.id.value,
                query: MyWorkQuery(
                    completedFrom: Timestamp(from), limit: ContractConstants.pageLimit.max, state: .done))
            guard generation == doneLatelyGeneration else { return }
            doneLatelyItems = page.data.sorted {
                ($0.completedAt?.date ?? $0.updatedAt.date) > ($1.completedAt?.date ?? $1.updatedAt.date)
            }
            if let blocked = page.blocked { myWorkBlocked.merge(blocked) { _, new in new } }
            doneLatelyStatus = .loaded
        } catch {
            guard generation == doneLatelyGeneration else { return }
            doneLatelyStatus = .failed
        }
    }

    /// Sets a Board column's work-in-progress limit: `nil` takes it away; `hard` lets the server refuse one more (D-396).
    /// The server takes the project's statuses whole and deletes a column that is left out, so the list is read again right
    /// before it is sent and the change is made on that fresh list, never on a cached one.
    @discardableResult
    public func setWipLimit(projectID: Uuid, statusID: Uuid, limit: Int?, mode: WipMode) async -> Bool {
        guard let api, let workspace else { return false }
        if let limit, !(1...99).contains(limit) { return false }
        let context = contextGeneration
        do {
            let fresh = try await api.getProject(workspaceId: workspace.id.value, projectId: projectID.value)
            guard context == contextGeneration else { return false }
            guard fresh.statuses.contains(where: { $0.id == statusID }) else {
                projectDetails[projectID] = fresh
                say(.wipLimitFailed)
                return false
            }
            let statuses = fresh.statuses.sorted { $0.position < $1.position }.map { status in
                let changed = status.id == statusID
                return PutProjectStatusesRequest.StatusesItem(
                    category: status.category,
                    glyph: PutProjectStatusesRequest.StatusesItem.Glyph(rawValue: status.glyph.rawValue),
                    id: status.id,
                    name: status.name,
                    tone: PutProjectStatusesRequest.StatusesItem.Tone(rawValue: status.tone.rawValue),
                    wipLimit: changed ? limit : status.wipLimit,
                    wipMode: PutProjectStatusesRequest.StatusesItem.WipMode(
                        rawValue: (changed ? mode : status.wipMode).rawValue))
            }
            let saved = try await api.putProjectStatuses(
                workspaceId: workspace.id.value, projectId: projectID.value,
                body: PutProjectStatusesRequest(statuses: statuses))
            guard context == contextGeneration else { return false }
            projectDetails[projectID] = saved
            return true
        } catch {
            guard context == contextGeneration else { return false }
            say(.wipLimitFailed)
            return false
        }
    }

    /// The words for a refused change to an item: the server's reason when the person can act on it.
    func sayWorkItemRefusal(_ error: any Error, projectID: Uuid?) {
        guard let api = error as? APIError else { return say(.projectFailed) }
        if api.code == .wipLimitReached, let refusal = api.wipLimitReached {
            let statuses = projectID.flatMap { projectDetails[$0] }?.statuses ?? []
            let name = statuses.first { $0.id == refusal.statusId }?.name ?? ""
            say(.wipLimitReached(status: name, limit: refusal.limit))
        } else if api.code == .blockedByOpenItem {
            say(.blockedByOpenItem)
        } else {
            say(.projectFailed)
        }
    }

    @discardableResult
    public func createProject(
        name: String,
        key: String?,
        templateID: String = "software",
        leadID: Uuid? = nil,
        startsOn: String? = nil,
        dueOn: String? = nil
    ) async -> ProjectDetail? {
        guard let api, let workspace else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cleanKey = key?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        do {
            let created = try await api.createProject(
                workspaceId: workspace.id.value,
                body: CreateProjectRequest(
                    dueOn: dueOn.map { .some($0) },
                    key: cleanKey?.isEmpty == false ? cleanKey : nil,
                    leadId: leadID.map { .some($0) },
                    name: trimmed,
                    startsOn: startsOn.map { .some($0) },
                    templateId: templateID))
            projectDetails[created.id] = created
            let summary = Project(
                archivedAt: created.archivedAt, createdAt: created.createdAt, createdBy: created.createdBy,
                description: created.description, dueOn: created.dueOn, id: created.id, key: created.key,
                leadId: created.leadId, name: created.name, startsOn: created.startsOn,
                templateName: created.templateName, updatedAt: created.updatedAt)
            projects.insert(summary, at: 0)
            await reloadProjectOverview()
            return created
        } catch {
            say(.projectFailed)
            return nil
        }
    }

    @discardableResult
    public func updateProject(
        _ projectID: Uuid,
        name: String? = nil,
        description: String? = nil,
        archived: Bool? = nil,
        startsOn: String?? = nil,
        dueOn: String?? = nil
    ) async -> ProjectDetail? {
        guard let api, let workspace else { return nil }
        do {
            let updated = try await api.updateProject(
                workspaceId: workspace.id.value,
                projectId: projectID.value,
                body: UpdateProjectRequest(
                    archived: archived, description: description, dueOn: dueOn, name: name, startsOn: startsOn))
            projectDetails[projectID] = updated
            if let index = projects.firstIndex(where: { $0.id == projectID }) {
                projects[index] = Project(
                    archivedAt: updated.archivedAt, createdAt: updated.createdAt, createdBy: updated.createdBy,
                    description: updated.description, dueOn: updated.dueOn, id: updated.id, key: updated.key,
                    leadId: updated.leadId, name: updated.name, startsOn: updated.startsOn,
                    templateName: updated.templateName, updatedAt: updated.updatedAt)
            }
            await reloadProjectOverview()
            return updated
        } catch {
            say(.projectFailed)
            return nil
        }
    }

    @discardableResult
    public func deleteProject(_ projectID: Uuid) async -> Bool {
        guard let api, let workspace else { return false }
        do {
            try await api.deleteProject(workspaceId: workspace.id.value, projectId: projectID.value)
            projects.removeAll { $0.id == projectID }
            projectDetails.removeValue(forKey: projectID)
            workItemsByProject.removeValue(forKey: projectID)
            if case .project(projectID) = projectSection { projectSection = .overview }
            await reloadProjectOverview()
            return true
        } catch {
            say(.projectFailed)
            return false
        }
    }

    @discardableResult
    public func createWorkItem(
        title: String,
        body: String = "",
        projectID: Uuid?,
        statusID: Uuid? = nil,
        typeID: Uuid? = nil,
        assigneeID: Uuid? = nil,
        priority: WorkItemPriority = .none,
        startsOn: String? = nil,
        dueOn: String? = nil,
        parentID: Uuid? = nil
    ) async -> WorkItem? {
        guard let api, let workspace else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 200 else { return nil }
        do {
            let made = try await api.createWorkItem(
                workspaceId: workspace.id.value,
                body: CreateWorkItemRequest(
                    assigneeId: assigneeID.map { .some($0) },
                    body: body.isEmpty ? nil : body,
                    bodyFormat: .markdown,
                    dueOn: dueOn.map { .some($0) },
                    parentId: parentID,
                    priority: CreateWorkItemRequest.Priority(rawValue: priority.rawValue),
                    projectId: projectID,
                    startsOn: startsOn.map { .some($0) },
                    statusId: statusID,
                    title: trimmed,
                    typeId: typeID))
            insertWorkItem(made)
            return made
        } catch {
            sayWorkItemRefusal(error, projectID: projectID)
            return nil
        }
    }

    /// Changes an item at once on screen and sends it. A refusal puts back only what this call changed, and only where the
    /// item still holds what this call set: a later change that the server took stays.
    /// `expectedUpdatedAt` makes the server refuse the change when the item was changed by someone else since.
    @discardableResult
    public func updateWorkItem(
        _ item: WorkItem,
        title: String? = nil,
        body: String? = nil,
        state: WorkItemState? = nil,
        statusID: Uuid? = nil,
        priority: WorkItemPriority? = nil,
        assigneeID: Uuid?? = nil,
        startsOn: String?? = nil,
        dueOn: String?? = nil,
        estimateMinutes: Int?? = nil,
        projectID: Uuid?? = nil,
        expectedUpdatedAt: Timestamp? = nil
    ) async -> WorkItem? {
        guard let api, let workspace else { return nil }
        let context = contextGeneration
        var optimistic = item
        var reverts: [(inout WorkItem) -> Void] = []
        func set<Value: Equatable>(_ path: WritableKeyPath<WorkItem, Value>, to value: Value?) {
            guard let value else { return }
            optimistic[keyPath: path] = value
            let before = item[keyPath: path]
            reverts.append { current in
                if current[keyPath: path] == value { current[keyPath: path] = before }
            }
        }
        set(\.title, to: title)
        set(\.body, to: body)
        set(\.state, to: state)
        set(\.statusId, to: statusID)
        set(\.priority, to: priority)
        set(\.assigneeId, to: assigneeID)
        set(\.startsOn, to: startsOn)
        set(\.dueOn, to: dueOn)
        set(\.estimateMinutes, to: estimateMinutes)
        set(\.projectId, to: projectID)
        applyWorkItemUpdate(optimistic)

        // Guarded changes of one item leave in order, each after the one before has landed (a key held, a day moved
        // twice). One that asks for an instant this app's own chain wrote or started from is guarded by what the last
        // change left instead: the copy the caller read still holds an instant before it. Somebody else's change in
        // between still makes the server refuse.
        var guardedBy = expectedUpdatedAt
        var landed: AsyncStream<Timestamp?>.Continuation?
        if let asked = expectedUpdatedAt {
            let before = ownGuardedWrites[item.id]
            let (stream, continuation) = AsyncStream<Timestamp?>.makeStream()
            landed = continuation
            var chain = before ?? OwnGuardedWrites()
            chain.remember(asked)
            chain.last = Task {
                for await value in stream { return value }
                return nil
            }
            ownGuardedWrites[item.id] = chain
            let builtOnChain = before?.known.contains(asked) == true
            if let previous = before?.last {
                if let left = await previous.value {
                    if builtOnChain { guardedBy = left }
                } else if builtOnChain {
                    // Somebody else's change broke the chain this was made on: it was said once, and the item read
                    // again; this change of the old copy goes quietly.
                    continuation.yield(nil)
                    continuation.finish()
                    var current = findCachedWorkItem(id: item.id) ?? optimistic
                    for revert in reverts { revert(&current) }
                    applyWorkItemUpdate(current)
                    return nil
                }
            }
            guard context == contextGeneration else {
                continuation.finish()
                return nil
            }
        }
        defer { landed?.finish() }

        do {
            let changed = try await api.updateWorkItem(
                workspaceId: workspace.id.value,
                itemId: item.id.value,
                body: UpdateWorkItemRequest(
                    assigneeId: assigneeID,
                    body: body,
                    bodyFormat: body == nil ? nil : .markdown,
                    dueOn: dueOn,
                    estimateMinutes: estimateMinutes,
                    expectedUpdatedAt: guardedBy,
                    priority: priority.map { UpdateWorkItemRequest.Priority(rawValue: $0.rawValue) },
                    projectId: projectID,
                    startsOn: startsOn,
                    state: state.map { UpdateWorkItemRequest.State(rawValue: $0.rawValue) },
                    status: statusID,
                    title: title))
            let saved = WorkItem(changed: changed)
            if landed != nil { ownGuardedWrites[item.id]?.remember(saved.updatedAt) }
            landed?.yield(saved.updatedAt)
            applyWorkItemUpdate(saved)
            return saved
        } catch {
            let changedElsewhere = (error as? APIError)?.code == .workItemChanged
            // A refusal for any other reason left the item as it was: what comes next is guarded as this was. Somebody
            // else's change breaks the chain: what was made on it gives way (`nil`).
            landed?.yield(changedElsewhere ? nil : guardedBy)
            guard context == contextGeneration else { return nil }
            if changedElsewhere {
                ownGuardedWrites[item.id]?.known = []
                say(.workItemChangedElsewhere)
                if let latest = try? await api.getWorkItem(workspaceId: workspace.id.value, itemId: item.id.value) {
                    guard context == contextGeneration else { return nil }
                    applyWorkItemUpdate(latest)
                    return nil
                }
                // The item could not be read again: at least what was refused does not stay on screen.
            }
            var current = findCachedWorkItem(id: item.id) ?? optimistic
            for revert in reverts { revert(&current) }
            applyWorkItemUpdate(current)
            if !changedElsewhere { sayWorkItemRefusal(error, projectID: item.projectId) }
            return nil
        }
    }

    @discardableResult
    public func deleteWorkItem(_ item: WorkItem) async -> Bool {
        guard let api, let workspace else { return false }
        let context = contextGeneration
        removeWorkItem(item.id)
        do {
            try await api.deleteWorkItem(workspaceId: workspace.id.value, itemId: item.id.value)
            if selectedWorkItem?.id == item.id { selectedWorkItem = nil }
            return true
        } catch {
            guard context == contextGeneration else { return false }
            insertWorkItem(item)
            say(.projectFailed)
            return false
        }
    }

    /// Plans an item for a bucket. Reports whether the server took it, so a caller says so only then.
    @discardableResult
    public func placeMyWorkItem(_ item: WorkItem, in bucket: MyWorkBucket) async -> Bool {
        guard let api, let workspace else { return false }
        let previous = myWorkPlacements[item.id.value]
        let context = contextGeneration
        if let key = bucket.sectionKey {
            myWorkPlacements[item.id.value] = MyWorkPlacement(
                rank: previous?.rank ?? "a0", section: key, updatedAt: Timestamp(.now))
            do {
                let result = try await api.placeMyWorkItem(
                    workspaceId: workspace.id.value,
                    itemId: item.id.value,
                    body: PlaceMyWorkRequest(section: key))
                myWorkPlacements[item.id.value] = result.placement
            } catch {
                guard context == contextGeneration else { return false }
                myWorkPlacements[item.id.value] = previous
                say(.projectFailed)
                return false
            }
        } else {
            myWorkPlacements.removeValue(forKey: item.id.value)
            do {
                try await api.unplaceMyWorkItem(workspaceId: workspace.id.value, itemId: item.id.value)
            } catch {
                guard context == contextGeneration else { return false }
                if let previous { myWorkPlacements[item.id.value] = previous }
                say(.projectFailed)
                return false
            }
        }
        return true
    }

    public func placeMyWorkItems(_ items: [WorkItem], in bucket: MyWorkBucket) async {
        guard let api, let workspace, !items.isEmpty else { return }
        let previous = myWorkPlacements
        let context = contextGeneration
        for item in items {
            if let key = bucket.sectionKey {
                myWorkPlacements[item.id.value] = MyWorkPlacement(
                    rank: previous[item.id.value]?.rank ?? "a0", section: key, updatedAt: Timestamp(.now))
            } else {
                myWorkPlacements.removeValue(forKey: item.id.value)
            }
        }
        do {
            let entries = items.map {
                PlaceMyWorkBulkRequest.PlacementsItem(itemId: $0.id, section: bucket.sectionKey)
            }
            let response = try await api.placeMyWorkItems(
                workspaceId: workspace.id.value,
                body: PlaceMyWorkBulkRequest(placements: entries))
            for entry in response.placements {
                if let placement = entry.placement {
                    myWorkPlacements[entry.itemId.value] = placement
                } else {
                    myWorkPlacements.removeValue(forKey: entry.itemId.value)
                }
            }
        } catch {
            guard context == contextGeneration else { return }
            myWorkPlacements = previous
            say(.projectFailed)
        }
    }

    @discardableResult
    public func setWorkspaceTimeZone(_ zoneIdentifier: String?) async -> Bool {
        guard let api, let workspace else { return false }
        do {
            _ = try await api.setWorkspaceTimeZone(
                workspaceId: workspace.id.value,
                body: SetWorkspaceTimeZoneRequest(timeZone: zoneIdentifier))
            await reloadProjectDashboard()
            return true
        } catch {
            say(.projectFailed)
            return false
        }
    }

    public func openWorkItem(id: Uuid) async {
        if let cached = findCachedWorkItem(id: id) {
            selectedWorkItem = cached
            return
        }
        guard let api, let workspace else { return }
        do {
            let fetched = try await api.getWorkItem(workspaceId: workspace.id.value, itemId: id.value)
            insertWorkItem(fetched)
            selectedWorkItem = fetched
        } catch {
            say(.projectFailed)
        }
    }

    public func openWorkItem(key: String) async {
        let normalized = key.uppercased()
        let allItems = Array(workItemsByProject.values.joined()) + noProjectItems + myWorkItems
        for item in allItems {
            guard let number = item.number, let pid = item.projectId,
                let projKey = projects.first(where: { $0.id == pid })?.key
            else { continue }
            if "\(projKey.uppercased())-\(number)" == normalized {
                selectedWorkItem = item
                return
            }
        }
        guard let api, let workspace else { return }
        do {
            let page = try await api.listWorkItems(
                workspaceId: workspace.id.value,
                query: WorkItemQuery(key: normalized, limit: 1))
            if let found = page.data.first {
                insertWorkItem(found)
                selectedWorkItem = found
            }
        } catch {
            say(.projectFailed)
        }
    }

    public func workItemKey(for item: WorkItem) -> String? {
        guard let number = item.number, let pid = item.projectId,
            let projKey = projects.first(where: { $0.id == pid })?.key
        else { return nil }
        return "\(projKey)-\(number)"
    }

    func findCachedWorkItem(id: Uuid) -> WorkItem? {
        if let found = myWorkItems.first(where: { $0.id == id }) { return found }
        if let found = noProjectItems.first(where: { $0.id == id }) { return found }
        for items in workItemsByProject.values {
            if let found = items.first(where: { $0.id == id }) { return found }
        }
        return nil
    }

    private func insertWorkItem(_ item: WorkItem) {
        if let projectID = item.projectId {
            var list = workItemsByProject[projectID] ?? []
            if let at = list.firstIndex(where: { $0.id == item.id }) {
                list[at] = item
            } else {
                list.insert(item, at: 0)
            }
            workItemsByProject[projectID] = list
        } else if let at = noProjectItems.firstIndex(where: { $0.id == item.id }) {
            noProjectItems[at] = item
        } else {
            noProjectItems.insert(item, at: 0)
        }
        if item.assigneeId == me?.user.id {
            if let at = myWorkItems.firstIndex(where: { $0.id == item.id }) {
                myWorkItems[at] = item
            } else if item.state == .`open` {
                myWorkItems.insert(item, at: 0)
            }
        }
        syncDoneLately(with: item)
    }

    private func applyWorkItemUpdate(_ item: WorkItem) {
        if let projectID = item.projectId {
            for (pid, var list) in workItemsByProject where pid != projectID {
                list.removeAll { $0.id == item.id }
                workItemsByProject[pid] = list
            }
            noProjectItems.removeAll { $0.id == item.id }
            var list = workItemsByProject[projectID] ?? []
            if let at = list.firstIndex(where: { $0.id == item.id }) {
                list[at] = item
            } else {
                list.insert(item, at: 0)
            }
            workItemsByProject[projectID] = list
        } else {
            for (pid, var list) in workItemsByProject {
                list.removeAll { $0.id == item.id }
                workItemsByProject[pid] = list
            }
            if let at = noProjectItems.firstIndex(where: { $0.id == item.id }) {
                noProjectItems[at] = item
            } else {
                noProjectItems.insert(item, at: 0)
            }
        }
        if let at = myWorkItems.firstIndex(where: { $0.id == item.id }) {
            myWorkItems[at] = item
        }
        if selectedWorkItem?.id == item.id { selectedWorkItem = item }
        syncDoneLately(with: item)
    }

    /// Keeps Done lately in step with a change made here: a finished item of mine joins it, a reopened one leaves it.
    /// Where Done lately begins: the start of the day six days before today, in the workspace's time zone.
    var doneLatelyFrom: Date {
        ProjectDateKey.startOfDay(daysBefore: 6, today: projectsTodayKey, timeZoneIdentifier: workspaceTimeZone)
    }

    private func syncDoneLately(with item: WorkItem) {
        let at = doneLatelyItems.firstIndex { $0.id == item.id }
        let finishedLately = (item.completedAt?.date ?? item.updatedAt.date) >= doneLatelyFrom
        if item.state == .done, item.assigneeId == me?.user.id, finishedLately {
            if let at { doneLatelyItems[at] = item } else { doneLatelyItems.insert(item, at: 0) }
        } else if let at {
            doneLatelyItems.remove(at: at)
        }
    }

    private func removeWorkItem(_ id: Uuid) {
        for (pid, var list) in workItemsByProject {
            list.removeAll { $0.id == id }
            workItemsByProject[pid] = list
        }
        noProjectItems.removeAll { $0.id == id }
        myWorkItems.removeAll { $0.id == id }
        doneLatelyItems.removeAll { $0.id == id }
        myWorkPlacements.removeValue(forKey: id.value)
    }

    func clearProjects() {
        ownGuardedWrites = [:]
        projectsGeneration += 1
        myWorkGeneration += 1
        workItemsGeneration += 1
        projectsOpen = false
        projectSection = .overview
        projects = []
        projectDetails = [:]
        projectsStatus = .idle
        projectOverview = nil
        projectDashboard = nil
        myWorkItems = []
        myWorkPlacements = [:]
        myWorkBlocked = [:]
        myWorkStatus = .idle
        doneLatelyGeneration += 1
        doneLatelyItems = []
        doneLatelyStatus = .idle
        workItemsTruncated = false
        workItemsByProject = [:]
        noProjectItems = []
        workItemsStatus = .idle
        selectedWorkItem = nil
    }
}

extension WorkItem {
    init(changed: ChangedWorkItem) {
        self.init(
            assigneeId: changed.assigneeId,
            body: changed.body,
            bodyFormat: changed.bodyFormat,
            commentCount: changed.commentCount,
            completedAt: changed.completedAt,
            createdAt: changed.createdAt,
            createdBy: changed.createdBy,
            depth: changed.depth,
            dueOn: changed.dueOn,
            estimateMinutes: changed.estimateMinutes,
            id: changed.id,
            number: changed.number,
            parentId: changed.parentId,
            priority: changed.priority,
            projectId: changed.projectId,
            rank: changed.rank,
            remainingMinutes: changed.remainingMinutes,
            startsOn: changed.startsOn,
            state: changed.state,
            statusId: changed.statusId,
            title: changed.title,
            typeId: changed.typeId,
            updatedAt: changed.updatedAt,
            updatedBy: changed.updatedBy)
    }
}
