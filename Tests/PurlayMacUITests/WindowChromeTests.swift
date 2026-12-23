import Foundation
import PurlayContract
import PurlayTokens
import Testing

@testable import PurlayMacUI

/// The window's frame: the sidebar's cards and mode switch, and how a channel is named beside its emblem.
@MainActor
@Suite("window chrome")
struct WindowChromeTests {
    @Test("the sidebar's cards and its quiet wells keep their words readable", arguments: Appearance.allCases)
    func sidebarContrast(_ appearance: Appearance) {
        let muted = Colors.inkMuted.value(in: appearance)
        #expect(RGBA.contrast(muted, NativePalette.sidebarLifted.value(in: appearance)) >= 4.5)
        #expect(RGBA.contrast(muted, NativePalette.sidebarWell.value(in: appearance)) >= 4.5)
    }

    @Test("beside its emblem a channel's name has no second hash; alone, it keeps it")
    func oneHash() throws {
        let channel = try JSONDecoder().decode(
            PurlayContract.Channel.self,
            from: Data(
                """
                {"id":"00000000-0000-4000-8000-0000000000c1","workspaceId":"00000000-0000-4000-8000-0000000000d1",
                "name":"general","topic":null,"type":"public","lastMessageAt":null,
                "state":{"lastReadMessageId":null,"unreadCount":0,"unreadMentionCount":0},"notificationLevel":"all",
                "starred":false,"sidebarGroupId":null,"peer":null,"peers":[],"memberCount":4,"incident":null,
                "codeRepository":null,"onlyAdminsPost":false}
                """.utf8))
        #expect(Words.nameBesideEmblem(channel) == "general")
        #expect(Words.channelLabel(channel) == "# general")
    }
}
