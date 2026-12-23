import Foundation
import PurlayContract

/// Where the people who run a server say how it treats what it is told, on what terms, and how to reach them. Each server names
/// its own (`InstanceInfo`), so the app never guesses one.
public struct ServerLinks: Sendable, Hashable {
    public let privacy: URL?
    public let terms: URL?
    public let support: URL?

    public init(_ instance: InstanceInfo) {
        privacy = Self.address(instance.privacyUrl, schemes: ["https"])
        terms = Self.address(instance.termsUrl, schemes: ["https"])
        support = Self.address(instance.supportUrl, schemes: ["https", "mailto"])
    }

    private static func address(_ text: String?, schemes: Set<String>) -> URL? {
        guard let text, let url = URL(string: text), let scheme = url.scheme?.lowercased(), schemes.contains(scheme)
        else {
            return nil
        }
        return url
    }
}
