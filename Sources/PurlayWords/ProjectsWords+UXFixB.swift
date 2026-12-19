import Foundation

extension ProjectsWords {
    /// A My work item planned for another bucket, said back with its Undo: "Moved to Do Today".
    public static func myWorkMoved(_ bucket: String) -> LocalizedStringResource {
        LocalizedStringResource("Moved to \(bucket)", bundle: .module)
    }
}
