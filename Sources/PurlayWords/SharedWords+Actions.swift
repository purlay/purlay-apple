import Foundation

/// Short verbs both apps' controls say: a button in a sheet's corner, a swipe action, a row's menu.
extension SharedWords {
    /// Closes a sheet or a panel that holds nothing to lose; a sheet with unsaved input says Cancel instead.
    public static let close = LocalizedStringResource("Close", bundle: .module)
    public static let remove = LocalizedStringResource("Remove", bundle: .module)
    public static let archive = LocalizedStringResource("Archive", bundle: .module)
    /// Sends a scheduled message at once.
    public static let sendNow = LocalizedStringResource("Send Now", bundle: .module)

    /// These verbs, so a test can look at each in every language.
    public static let fixedActions: [LocalizedStringResource] = [close, remove, archive, sendNow]
    public static let undo = LocalizedStringResource("Undo", bundle: .module)
}
