import Foundation
import PurlayContract

/// Which view inside the Projects module is active.
public enum ProjectSection: Hashable, Sendable {
    case overview
    case myWork
    case noProject
    case project(Uuid)
}
