import PurlayKit
import PurlayModuleAPI
import PurlayWords
import SwiftUI

/// Module descriptor for Purlay's projects experience across iPhone, iPad, and Mac.
@MainActor
public struct ProjectsFeature: FeatureModule {
    public let id: ModuleID = .projects
    public let title: LocalizedStringResource = ProjectsWords.projects
    public let systemImage = "folder.badge.gearshape"

    private let model: AppModel?

    public init(model: AppModel? = nil) {
        self.model = model
    }

    public func makeRoot() -> AnyView {
        if let model {
            return AnyView(ProjectsRootView(model: model))
        }
        return AnyView(Text(ProjectsWords.projects))
    }
}
