import Foundation

/// Extracts work item references (`KEY-12` tokens or `/projects/i/<uuid>` links) from message text without touching UI frameworks.
public struct WorkItemReferenceHit: Hashable, Sendable {
    public enum Target: Hashable, Sendable {
        case key(String)
        case itemID(String)
    }

    public let display: String
    public let target: Target

    public init(display: String, target: Target) {
        self.display = display
        self.target = target
    }
}

public enum WorkItemReferenceParser {
    public static func references(in content: String) -> [WorkItemReferenceHit] {
        let keyPattern = #/(?:^|[\s(])([A-Z][A-Z0-9]{1,9}-[1-9][0-9]*)\b/#
        let linkPattern = #/https?://[^\s)]+/projects/i/([0-9a-fA-F-]{36})/#
        var hits: [WorkItemReferenceHit] = []
        var seen = Set<WorkItemReferenceHit.Target>()

        for match in content.matches(of: linkPattern) {
            let id = String(match.output.1).lowercased()
            let target = WorkItemReferenceHit.Target.itemID(id)
            if seen.insert(target).inserted {
                hits.append(WorkItemReferenceHit(display: String(match.output.0), target: target))
            }
        }
        for match in content.matches(of: keyPattern) {
            let key = String(match.output.1)
            let target = WorkItemReferenceHit.Target.key(key)
            if seen.insert(target).inserted {
                hits.append(WorkItemReferenceHit(display: key, target: target))
            }
        }
        return hits
    }
}
