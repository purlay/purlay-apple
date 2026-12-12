import Foundation
import PurlayContract
import PurlayKit
import PurlayTestSupport
import PurlayTokens
import PurlayWords
import SwiftUI
import Synchronization
import Testing

@testable import PurlayMacUI

@MainActor
@Suite("macOS Projects & design system integration")
struct ProjectsRedesignTests {
    private func makeModel() -> AppModel {
        let env = AppEnvironment(
            transport: DummyTransport(),
            sessions: InMemorySessionStore(),
            preferences: TestPreferences(),
            authenticator: DummyAuthenticator(),
            appVersion: SemanticVersion(0, 10, 2),
            identity: AppIdentity(bundleIdentifier: "dev.purlay.mac.tests", platform: .macOS),
            deviceName: "Test Mac",
            allowsLocalHTTP: true,
            dataDirectory: FileManager.default.temporaryDirectory,
            openSocket: { _, _ in preconditionFailure("tests open no socket") },
            schedule: { _, _ in {} },
            owner: InMemoryOwnerMemory()
        )
        return AppModel(env)
    }

    @Test("RootView and MainView support both EmptyView convenience init and generic slot injection")
    func genericSlotInitializers() {
        let model = makeModel()
        _ = RootView(model: model)
        _ = MainView(model: model)
        _ = RootView(model: model) {
            Text("Projects Slot")
        } workItemInspector: { item in
            Text(item.title)
        }
        _ = MainView(model: model) {
            Text("Projects Slot")
        } workItemInspector: { item in
            Text(item.title)
        }
    }

    @Test("TokenBinding handles .work typography family and multi-layer TokenShadow")
    func workTypographyAndShadows() {
        let workStyles = Typography.all.filter { $0.family == .work }
        #expect(!workStyles.isEmpty)
        for style in workStyles {
            let font = style.nsFont
            let line = font.ascender - font.descender + font.leading + style.lineSpacing
            #expect(abs(line - style.lineHeightPoints) < 0.01, "\(style.name)")
        }
        #expect(Shadows.shadowRaised.layers(in: .light).count >= 2)
        #expect(Shadows.shadowRaised.layers(in: .dark).count >= 2)
    }

    @Test("WorkItemReferenceParser extracts ticket keys and item URLs for message chips")
    func referenceChipsParsing() {
        let body =
            "Please check PRJ-101 and DES-12, plus https://app.purlay.dev/projects/i/019b0000-0000-7000-8000-000000000701"
        let hits = WorkItemReferenceParser.references(in: body)
        #expect(hits.contains(where: { $0.target == .key("PRJ-101") }))
        #expect(hits.contains(where: { $0.target == .key("DES-12") }))
        #expect(hits.contains(where: { $0.target == .itemID("019b0000-0000-7000-8000-000000000701") }))
    }

    @Test("Inbox update headlines cover all Projects update kinds")
    func projectUpdateHeadlines() throws {
        let kinds = [
            "work_item_assigned",
            "work_item_mentioned",
            "work_item_commented",
            "work_item_status_changed",
            "work_item_unblocked",
            "project_due_changed",
        ]
        for (idx, kind) in kinds.enumerated() {
            let json = """
                {"id":"00000000-0000-4000-8000-00000000210\(idx)","module":"projects","kind":"\(kind)",\
                "actorId":null,"subject":{"type":"work_item","id":"00000000-0000-4000-8000-00000000310\(idx)"},\
                "params":{"title":"Ship v2"},"readAt":null,"createdAt":"2026-12-10T10:00:00.000Z"}
                """
            let entry = try JSONDecoder().decode(InboxEntry.self, from: Data(json.utf8))
            let row = InboxUpdates.row(entry)
            let headline = Words.updateHeadline(row, who: "Ada")
            #expect(!headline.isEmpty)
        }
    }

    @Test("ProductMode uses Chat label instead of Messages")
    func productModeChatLabel() {
        #expect(ProductMode.chat.title.key == "Chat")
        #expect(ProductMode.projects.title.key == ProjectsWords.projects.key)
    }

    @Test(
        "Unified sidebar navSurface and navSelected maintain WCAG AA contrast in both appearances",
        arguments: Appearance.allCases)
    func unifiedSidebarContrast(_ appearance: Appearance) {
        let navSurface = Colors.navSurface.value(in: appearance)
        let navSelected = Colors.navSelected.value(in: appearance)
        let ink = Colors.ink.value(in: appearance)
        let inkMuted = Colors.inkMuted.value(in: appearance)
        let accentText = Colors.accentText.value(in: appearance)

        #expect(RGBA.contrast(ink, navSurface) >= 7.0)
        #expect(RGBA.contrast(inkMuted, navSurface) >= 4.5)
        #expect(RGBA.contrast(ink, navSelected) >= 7.0)
        #expect(RGBA.contrast(accentText, navSelected) >= 4.5)
    }
}

private struct DummyTransport: HTTPTransport {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        HTTPResponse(status: 204)
    }
}

private struct DummyAuthenticator: WebAuthenticator {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        url
    }
}

private final class TestPreferences: PreferenceStore {
    private let values = Mutex<[String: String]>([:])
    func string(for key: String) -> String? { values.withLock { $0[key] } }
    func set(_ value: String?, for key: String) { values.withLock { $0[key] = value } }
    func removeValues(withPrefix prefix: String) {
        values.withLock { $0 = $0.filter { !$0.key.hasPrefix(prefix) } }
    }
}
