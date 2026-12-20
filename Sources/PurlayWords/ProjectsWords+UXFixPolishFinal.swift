import Foundation

extension ProjectsWords {
    /// The line under a project's name on the Overview: the title of its current stage, which the workspace wrote.
    public static func stageLine(_ stage: String) -> LocalizedStringResource {
        LocalizedStringResource("Stage: \(stage)", bundle: .module)
    }
}
