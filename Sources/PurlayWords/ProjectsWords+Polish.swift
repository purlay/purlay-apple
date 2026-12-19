import Foundation

/// What the Projects screens say after the iPad and accessibility review (IPD, A11Y): folds, Timeline moves without a drag,
/// the dates sheet, the create sheet's discard question and the delete question that names the item.
extension ProjectsWords {
    /// A fold's state, as VoiceOver says it after the fold's name.
    public static let foldExpanded = SharedWords.expanded
    public static let foldCollapsed = SharedWords.collapsed

    public static let timelineMoveToToday = calendarMoveToToday
    public static let timelineChangeDatesMenu = LocalizedStringResource("Set Dates…", bundle: .module)
    public static let datesSave = LocalizedStringResource("Save Dates", bundle: .module)

    /// The create sheet's field for the project an item goes in.
    public static let createItemProject = LocalizedStringResource("Project", bundle: .module)
    public static let discardItemTitle = LocalizedStringResource("Discard This Work Item?", bundle: .module)
    public static let discardItemMessage = LocalizedStringResource("What you typed will be lost.", bundle: .module)
    public static let discardItem = LocalizedStringResource("Discard", bundle: .module)
    public static let keepEditing = LocalizedStringResource("Keep Editing", bundle: .module)

    public static func deleteNamedItemConfirm(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("This permanently removes “\(name)” and cannot be undone.", bundle: .module)
    }

    /// The view-mode menu that stands in for the tabs where they do not fit (a phone, a large text size).
    public static let viewModeMenu = LocalizedStringResource("View", bundle: .module)

    /// Asked before the Set Dates sheet closes with changes not saved.
    public static let datesDiscardTitle = LocalizedStringResource("Discard Date Changes?", bundle: .module)
    public static let datesDiscardMessage = LocalizedStringResource(
        "The dates you chose will not be saved.", bundle: .module)
}

/// A fold's state has one home, shared by the iPhone's sidebar sections and the Projects folds.
extension SharedWords {
    public static let expanded = LocalizedStringResource("Expanded", bundle: .module)
    public static let collapsed = LocalizedStringResource("Collapsed", bundle: .module)
}
