import Foundation

/// Localized interface copy for the cross-platform `FeatureProjects` module (iPhone, iPad and Mac).
/// Every resource is translated once in `PurlayWords`' catalogue so all three form factors stay in sync.
public enum ProjectsWords {
    public static let projects = LocalizedStringResource("Projects", bundle: .module)
    public static let overview = LocalizedStringResource("Overview", bundle: .module)
    public static let myWork = LocalizedStringResource("My Work", bundle: .module)
    public static let noProject = LocalizedStringResource("No Project", bundle: .module)
    public static let newProject = LocalizedStringResource("New Project", bundle: .module)
    public static let newWorkItem = LocalizedStringResource("New Work Item", bundle: .module)
    public static let createProject = LocalizedStringResource("Create Project", bundle: .module)
    public static let createItem = LocalizedStringResource("Create Item", bundle: .module)
    public static let projectName = LocalizedStringResource("Project Name", bundle: .module)
    public static let projectKey = LocalizedStringResource("Project Key", bundle: .module)
    public static let template = LocalizedStringResource("Template", bundle: .module)
    public static let templateSoftware = LocalizedStringResource("Software Delivery", bundle: .module)
    public static let templateProduct = LocalizedStringResource("Product Launch", bundle: .module)
    public static let templateOperations = LocalizedStringResource("Operations", bundle: .module)
    public static let activeProjectsHeading = LocalizedStringResource("Active Projects", bundle: .module)
    public static let archivedProjectsHeading = LocalizedStringResource("Archived Projects", bundle: .module)

    // View modes & density
    public static let listMode = LocalizedStringResource("List", bundle: .module)
    public static let boardMode = LocalizedStringResource("Board", bundle: .module)
    public static let timelineMode = LocalizedStringResource("Timeline", bundle: .module)
    public static let calendarMode = LocalizedStringResource("Calendar", bundle: .module)
    public static let density = LocalizedStringResource("Card Density", bundle: .module)
    public static let densityCompact = LocalizedStringResource("Compact Cards", bundle: .module)
    public static let densityComfortable = LocalizedStringResource("Comfortable Cards", bundle: .module)
    public static let densitySpacious = LocalizedStringResource("Spacious Cards", bundle: .module)

    // Overview KPIs & health
    public static let onTrack = LocalizedStringResource("On Track", bundle: .module)
    public static let atRisk = LocalizedStringResource("At Risk", bundle: .module)
    public static let offTrack = LocalizedStringResource("Off Track", bundle: .module)
    public static let activeProjectsCountLabel = LocalizedStringResource("Active Projects Label", bundle: .module)
    public static let overdueLabel = LocalizedStringResource("Overdue", bundle: .module)
    public static let dueToday = LocalizedStringResource("Due Today", bundle: .module)
    public static let openWork = LocalizedStringResource("Open Items", bundle: .module)
    public static let completedWork = SharedWords.done
    public static let blockedWork = LocalizedStringResource("Blocked", bundle: .module)
    public static let noProjectsYet = LocalizedStringResource("No Projects Yet", bundle: .module)
    public static let noProjectsDescription = LocalizedStringResource(
        "Create a project to organize deliverables, track health and plan work with your team.", bundle: .module)

    // My Work buckets
    public static let bucketToPlan = LocalizedStringResource("To Plan", bundle: .module)
    public static let bucketToday = LocalizedStringResource("Do Today", bundle: .module)
    public static let bucketNextWeek = LocalizedStringResource("Do Next Week", bundle: .module)
    public static let bucketLater = LocalizedStringResource("Do Later", bundle: .module)
    public static let myWorkEmpty = LocalizedStringResource("Nothing Assigned to You", bundle: .module)
    public static let myWorkEmptyDescription = LocalizedStringResource(
        "Work items assigned to you across projects appear here for personal planning.", bundle: .module)
    public static let moveToBucket = LocalizedStringResource("Plan For…", bundle: .module)
    public static let markComplete = LocalizedStringResource("Mark Complete", bundle: .module)
    public static let reopenItem = LocalizedStringResource("Reopen Item", bundle: .module)
    public static let selectItems = LocalizedStringResource("Select", bundle: .module)
    public static let clearSelection = LocalizedStringResource("Clear Selection", bundle: .module)

    // No Project & Filters
    public static let noProjectEmpty = LocalizedStringResource("No Unassigned Items", bundle: .module)
    public static let noProjectEmptyDescription = LocalizedStringResource(
        "Items without a project, including quick tasks and triage notes, live here.", bundle: .module)
    public static let filterMineOnly = LocalizedStringResource("Mine", bundle: .module)
    public static let filterOverdueOnly = LocalizedStringResource("Overdue Only", bundle: .module)
    public static let hideCompleted = LocalizedStringResource("Hide Completed", bundle: .module)
    public static let filterByPriority = LocalizedStringResource("Priority", bundle: .module)
    public static let searchWorkItemsPrompt = LocalizedStringResource("Filter work items", bundle: .module)
    public static let noMatchingItems = LocalizedStringResource("No Matching Work Items", bundle: .module)
    public static let noMatchingItemsHint = LocalizedStringResource(
        "Try adjusting or clearing your active filters.", bundle: .module)
    public static let resetFilters = LocalizedStringResource("Reset Filters Label", bundle: .module)
    public static let quickAddPlaceholder = LocalizedStringResource("Add a work item…", bundle: .module)

    // Work Item Detail
    public static let itemTitlePlaceholder = LocalizedStringResource("Work item title", bundle: .module)
    public static let itemDescription = LocalizedStringResource("Description", bundle: .module)
    public static let itemDescriptionPlaceholder = LocalizedStringResource(
        "Add context, acceptance criteria or notes…", bundle: .module)
    public static let statusLabel = LocalizedStringResource("Work Status", bundle: .module)
    public static let priorityLabel = LocalizedStringResource("Priority", bundle: .module)
    public static let assigneeLabel = LocalizedStringResource("Assignee", bundle: .module)
    public static let unassigned = LocalizedStringResource("Unassigned", bundle: .module)
    public static let dueDateLabel = LocalizedStringResource("Due Date", bundle: .module)
    public static let startDateLabel = LocalizedStringResource("Start Date", bundle: .module)
    public static let estimateLabel = LocalizedStringResource("Estimate", bundle: .module)
    public static let noDueDate = LocalizedStringResource("No Date", bundle: .module)
    public static let deleteItem = LocalizedStringResource("Delete Work Item", bundle: .module)
    public static let deleteItemConfirm = LocalizedStringResource(
        "This permanently removes the work item and cannot be undone.", bundle: .module)
    public static let workItemUpdated = LocalizedStringResource("Updated", bundle: .module)
    public static let loadProjectsFailed = LocalizedStringResource("Couldn’t load projects.", bundle: .module)
    public static let loadingProjects = LocalizedStringResource("Loading projects…", bundle: .module)

    // Priorities
    public static let priorityNone = LocalizedStringResource("No Priority", bundle: .module)
    public static let priorityLow = LocalizedStringResource("Low", bundle: .module)
    public static let priorityMedium = LocalizedStringResource("Medium", bundle: .module)
    public static let priorityHigh = LocalizedStringResource("High", bundle: .module)
    public static let priorityUrgent = LocalizedStringResource("Urgent", bundle: .module)

    // Counts (plural-safe in English)
    public static func itemsCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) items", bundle: .module)
    }

    public static func overdueItemsCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) overdue items", bundle: .module)
    }

    public static func daysOverdue(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) days late", bundle: .module)
    }

    public static func estimateMinutes(_ minutes: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(minutes) minutes", bundle: .module)
    }

    public static func selectedItemsCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) items selected", bundle: .module)
    }

    public static let fixed: [LocalizedStringResource] = [
        projects, overview, myWork, noProject, newProject, newWorkItem, createProject, createItem,
        projectName, projectKey, template, templateSoftware, templateProduct, templateOperations,
        activeProjectsHeading, archivedProjectsHeading, listMode, boardMode, density, densityCompact,
        densityComfortable, densitySpacious, onTrack, atRisk, offTrack, activeProjectsCountLabel,
        overdueLabel, dueToday, openWork, completedWork, blockedWork, noProjectsYet,
        noProjectsDescription, bucketToPlan, bucketToday, bucketNextWeek, bucketLater, myWorkEmpty,
        myWorkEmptyDescription, moveToBucket, markComplete, reopenItem, selectItems, clearSelection,
        noProjectEmpty, noProjectEmptyDescription, filterMineOnly, filterOverdueOnly, hideCompleted,
        filterByPriority, searchWorkItemsPrompt, noMatchingItems, noMatchingItemsHint, resetFilters,
        quickAddPlaceholder, itemTitlePlaceholder,
        itemDescription, itemDescriptionPlaceholder, statusLabel, priorityLabel, assigneeLabel,
        unassigned, dueDateLabel, startDateLabel, estimateLabel, noDueDate, deleteItem,
        deleteItemConfirm, workItemUpdated, loadProjectsFailed, loadingProjects,
        priorityNone, priorityLow, priorityMedium, priorityHigh, priorityUrgent,
    ]
}
