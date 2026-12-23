import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

@Suite("the addresses a server publishes")
@MainActor
struct ServerLinksTests {
    private func instance(privacy: String? = nil, terms: String? = nil, support: String? = nil) -> InstanceInfo {
        InstanceInfo(
            allowedEmailDomains: [], displayName: "Purlay", privacyUrl: privacy, requireAccountApproval: false,
            supportUrl: support, termsUrl: terms)
    }

    @Test("are read from the server, and one it does not give is no address")
    func published() async {
        let h = ModelHarness()
        h.server.edit {
            $0.instance = instance(privacy: "https://example.com/privacy", support: "mailto:help@example.com")
        }
        await h.signedIn()
        let links = await h.model.serverLinks()
        #expect(links?.privacy?.absoluteString == "https://example.com/privacy")
        #expect(links?.terms == nil)
        #expect(links?.support?.absoluteString == "mailto:help@example.com")
    }

    @Test("are read before anybody signs in, and no session goes with the question")
    func signedOut() async {
        let h = ModelHarness()
        h.server.edit { $0.instance = instance(terms: "https://example.com/terms") }
        await h.model.launch()
        #expect(h.model.phase == .signedOut)
        #expect(await h.model.serverLinks()?.terms?.absoluteString == "https://example.com/terms")
        let asked = h.server.requests.last
        #expect(asked?.url.path == "/api/instance")
        #expect(asked?.headers["Cookie"] == nil)
    }

    @Test("are none when the server cannot say")
    func unanswered() async {
        let h = ModelHarness()
        await h.signedIn()
        #expect(await h.model.serverLinks() == nil)
    }

    @Test(
        "are only pages on the web, and a mail address only for support",
        arguments: [
            "javascript:alert(1)", "http://example.com", "purlay://auth", "file:///etc/hosts", "",
            "mailto:a@example.com",
        ])
    func refused(_ address: String) {
        let links = ServerLinks(instance(privacy: address, terms: address, support: address))
        #expect(links.privacy == nil)
        #expect(links.terms == nil)
        #expect((links.support == nil) == !address.hasPrefix("mailto:"))
    }
}
