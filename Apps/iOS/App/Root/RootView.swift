import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// One screen per phase of the app's model, with what the model said to the person above it. Only system components: navigation
/// chrome and materials are the system's, and any OS-version branching lives in `PurlayDesign`, never here.
struct RootView: View {
    let sessions: WorkspaceSessions
    /// The mark the entry screens share, drawn once over them: it travels from the launch screen's place to Welcome and back.
    @Namespace private var brand
    @AppStorage("app.appearance") private var appearance = "system"

    private var model: AppModel { sessions.active }

    var body: some View {
        let screen = RootScreen(model)
        // The switch sits inside the animated container, so a screen that leaves animates as well as the one that arrives.
        ZStack { content(screen) }
            .entryMark(in: brand, shown: screen.showsMark)
            .purlayAnimation(.smooth, value: screen)
            .safeAreaInset(edge: .top, spacing: 0) { NoticeList(model: model) }
            .preferredColorScheme(preferredScheme)
    }

    private var preferredScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    @ViewBuilder
    private func content(_ screen: RootScreen) -> some View {
        switch screen {
        case .busy(let busy): ConnectingView(busy: busy, brand: brand)
        case .problem(let problem):
            ProblemView(
                problem: problem, retry: { await RootActions.retry(model) },
                returnWorkspace: sessions.returnWorkspace?.name,
                returnToWorkspace: { await sessions.returnToPreviousWorkspace() })
        case .signIn:
            WelcomeView(
                server: model.server?.origin.host(), brand: brand, serverLinks: { await model.serverLinks() },
                signIn: { await RootActions.signIn(model) })
        case .ready, .twoFactorRequired, .noWorkspace: WorkspaceShell(sessions: sessions)
        }
    }
}

/// The server cannot be used, and the clear action to recover.
private struct ProblemView: View {
    @Environment(\.openURL) private var openURL
    let problem: ServerProblem
    let retry: () async -> Void
    let returnWorkspace: String?
    let returnToWorkspace: () async -> Void

    private var symbol: String {
        switch problem {
        case .unreachable: "wifi.exclamationmark"
        case .notAPurlayServer: "network.slash"
        case .rateLimited: "clock.badge.exclamationmark"
        case .appTooOld: "arrow.down.app"
        case .serverTooOld: "server.rack"
        case .unusableOrigin: "exclamationmark.triangle"
        }
    }

    private var downloadURL: URL? {
        guard case .appTooOld(let minimum) = problem,
            let raw = minimum.downloadUrl,
            let url = URL(string: raw),
            url.scheme == "https"
        else { return nil }
        return url
    }

    var body: some View {
        let words = EngineWords.problem(problem)
        Scrolling {
            ContentUnavailableView {
                Label(words.title, systemImage: symbol)
            } description: {
                Text(words.detail)
            }
        }
        .purlayBottomBar {
            VStack(spacing: Spacing.space2) {
                if let downloadURL {
                    Button {
                        openURL(downloadURL)
                    } label: {
                        Text(Words.updatePurlay).frame(maxWidth: .infinity)
                    }
                    .purlayButton(.primary)
                } else {
                    Button {
                        Task { await retry() }
                    } label: {
                        Text(EngineWords.tryAgain).frame(maxWidth: .infinity)
                    }
                    .purlayButton(.primary)
                }

                if let returnWorkspace {
                    Button {
                        Task { await returnToWorkspace() }
                    } label: {
                        Text(Words.backToWorkspace(returnWorkspace)).frame(maxWidth: .infinity)
                    }
                    .purlayButton(.secondary)
                }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .purlayCanvas()
    }
}

/// What the model said that is not a screen of its own, each to be dismissed, on the glass the notices share. VoiceOver does not
/// read a banner that appears on its own, so each new one is announced, once.
struct NoticeList: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let model: AppModel

    /// The space above the notices. A landscape iPhone hides the status bar and leaves no top safe area, so the notices keep
    /// their own margin there instead of touching the screen's edge; elsewhere the status bar's area is the margin.
    nonisolated static func topMargin(_ verticalSizeClass: UserInterfaceSizeClass?) -> CGFloat {
        verticalSizeClass == .compact ? 8 : 0
    }

    /// What a notice says in this app. The chat feed says in place that messages did not load (the channel's mark, whether or
    /// not it already shows messages), with Try Again, so the engine's notice of it would say the same thing twice; the Mac
    /// says it. iOS draws no other screen that reads `.loadFailed` yet: one that does says it in place too, or this changes.
    nonisolated static func words(_ kind: Notice.Kind) -> LocalizedStringResource? {
        if case .loadFailed = kind { return nil }
        return EngineWords.notice(kind)
    }

    var body: some View {
        PurlayNoticeStack {
            ForEach(Self.distinct(model.notices, by: \.kind)) { notice in
                if let words = Self.words(notice.kind) {
                    NoticeBanner(words: words) {
                        // The one banner stands for every time the same thing was said.
                        for said in model.notices where said.kind == notice.kind { model.dismiss(said) }
                    }
                    .purlayNoticeTransition()
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, Self.topMargin(verticalSizeClass))
        .purlayAnimation(.smooth, value: model.notices)
        // A notice this app does not show is dismissed as it arrives, so the model does not keep it for the session.
        .onChange(of: model.notices, initial: true) { _, notices in
            for notice in notices where Self.words(notice.kind) == nil { model.dismiss(notice) }
        }
        .onChange(of: model.notices) { old, new in
            // What is already on a banner is not read out again when it is said again.
            let sentences = Self.arrivals(from: old, to: new)
                .filter { arrived in !old.contains { $0.kind == arrived.kind } }
                .compactMap { Self.words($0.kind) }
            guard !sentences.isEmpty else { return }
            AccessibilityNotification.Announcement(sentences.map { String(localized: $0) }.joined(separator: "\n"))
                .post()
        }
    }

    /// The first of each thing said, in order: the same sentence said again is one banner, not a stack of them.
    nonisolated static func distinct<Item, Key: Equatable>(_ items: [Item], by key: (Item) -> Key) -> [Item] {
        var kept: [Item] = []
        for item in items where !kept.contains(where: { key($0) == key(item) }) { kept.append(item) }
        return kept
    }

    /// The notices in `new` that were not in `old`, in the order they are shown: each is announced when it arrives, never again.
    nonisolated static func arrivals<Item: Identifiable>(from old: [Item], to new: [Item]) -> [Item] {
        let shown = Set(old.map(\.id))
        return new.filter { !shown.contains($0.id) }
    }
}
