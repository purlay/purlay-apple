import PurlayContract
import Testing

@testable import PurlayKit

@Suite("where a push notice points")
struct PushPlaceTests {
    let channel = "0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6"
    let root = "0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f7"

    @Test("a channel's path names its workspace and channel; a thread's adds its root")
    func places() throws {
        let plain = try #require(PushPlace.parse("/w/acme-labs/c/\(channel)"))
        #expect(plain.workspaceSlug == "acme-labs")
        #expect(plain.channel == Uuid(channel))
        #expect(plain.thread == nil)
        let thread = try #require(PushPlace.parse("/w/acme-labs/c/\(channel)?thread=\(root)"))
        #expect(thread.thread == Uuid(root))
    }

    @Test(
        "anything else points nowhere",
        arguments: [
            "", "/w/acme-labs", "/w/acme-labs/c/not-a-channel",
            "https://purlay.app/w/acme-labs/c/0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6",
            "/w//c/0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6",
            "/w/acme-labs/c/0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6?thread=x",
            "/w/acme-labs/c/0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6?message=0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6",
            "/w/acme-labs/c/0195f2c0-5a6b-7c8d-9e0f-a1b2c3d4e5f6/extra",
        ])
    func nowhere(path: String) {
        #expect(PushPlace.parse(path) == nil)
    }
}
