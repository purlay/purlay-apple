import Foundation
import PurlayContract

/// Where a push notice points, read from the site path the server puts in it: `/w/{slug}/c/{channel}`, and
/// `?thread={root}` when it is about a thread's replies. A reply typed into the notice goes there.
public struct PushPlace: Equatable, Sendable {
    public let workspaceSlug: String
    public let channel: Uuid
    public let thread: Uuid?

    public static func parse(_ path: String) -> PushPlace? {
        guard let parts = URLComponents(string: path), parts.scheme == nil, parts.host == nil, parts.fragment == nil
        else { return nil }
        let segments = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count == 5, segments[0].isEmpty, segments[1] == "w", segments[3] == "c",
            let slug = String(segments[2]).removingPercentEncoding, !slug.isEmpty, slug.count <= 100,
            let channelText = String(segments[4]).removingPercentEncoding, let channel = Uuid(channelText)
        else { return nil }
        let query = parts.queryItems ?? []
        guard query.count <= 1, query.allSatisfy({ $0.name == "thread" }) else { return nil }
        let thread = query.first?.value.flatMap(Uuid.init)
        guard query.isEmpty || thread != nil else { return nil }
        return PushPlace(workspaceSlug: slug, channel: channel, thread: thread)
    }
}
