import FeatureChat
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayModuleAPI
import PurlayTokens
import PurlayWords
import SwiftUI

/// The signed-in shell borrows the Kit's authority and owns the presentation of destinations this build ships.
@MainActor
enum WorkspaceDestinations {
    static func features(
        for model: AppModel,
        onOpenChannel: (@MainActor (Uuid) -> Void)? = nil,
        onNewWorkspace: (@MainActor () -> Void)? = nil
    ) -> [any FeatureModule] {
        guard let workspace = model.workspace else { return [] }
        let registry = ModuleRegistry([
            ChatFeature(
                model: model, workspace: workspace.id, title: Words.chat, words: Words.chatStrings,
                onOpenChannel: onOpenChannel, onNewWorkspace: onNewWorkspace)
        ])
        let allowed: Set<ModuleID> = ChatFeature.isAvailable(model: model, workspace: workspace.id) ? [.chat] : []
        return registry.enabled(allowed: allowed)
    }
}

struct WorkspaceShell: View {
    enum ShellTab: Hashable {
        case feature(ModuleID)
        case inbox
        case topics
        case saved
        case search
        /// A channel picked in an iPad's sidebar; on a phone the same channel is pushed in Chat.
        case channel(Uuid)
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedTab: ShellTab? = .feature(.chat)
    /// The channel pushed in Chat on a phone. On iPad the channel is the sidebar's selection instead, and either becomes the
    /// other when the width changes, so a channel stays open.
    @State private var chatPath: [Uuid] = []
    /// What the person arranged in the iPad sidebar (sections hidden from the bar, order), kept on this device.
    @AppStorage("workspace.sidebar") private var sidebarCustomization = TabViewCustomization()
    /// The channel a page (inbox, topics, saved, search) has opened on top of itself, so Back returns to that page.
    @State private var pagePaths: [ShellTab: [Uuid]] = [:]
    @State private var showingDrawer = false
    @State private var showingAccount = false
    @State private var showingCreateWorkspace = false
    @State private var confirmSignOut = false
    /// A sign-out asked for while messages are unsent: it waits for the person to accept that they are deleted.
    @State private var signOutLosingUnsent: SignOutScope?
    let sessions: WorkspaceSessions

    var body: some View {
        let model = sessions.active
        let features = WorkspaceDestinations.features(
            for: model,
            onOpenChannel: { channelID in openChannelInChat(channelID) },
            onNewWorkspace: { showingCreateWorkspace = true })
        ZStack(alignment: .leading) {
            Group {
                if features.isEmpty {
                    empty(model)
                } else {
                    adaptiveShell(features, model: model)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        if !showingDrawer, sizeClass != .regular,
                            value.startLocation.x < 28,
                            value.translation.width > 56,
                            abs(value.translation.height) < 60,
                            currentPathIsEmpty
                        {
                            showingDrawer = true
                        }
                    }
            )
            .accessibilityHidden(showingDrawer)

            if let workspace = model.workspace {
                WorkspaceDrawer(
                    sessions: sessions,
                    activeWorkspace: workspace,
                    isOpen: showingDrawer,
                    onDismiss: { showingDrawer = false },
                    onCreateWorkspace: { showingCreateWorkspace = true },
                    onOpenAccount: { showingAccount = true }
                )
                .zIndex(20)
            }
        }
        .onChange(of: ObjectIdentifier(model)) { _, _ in
            // Reset navigation before the workspace's tabs change (iOS 27 TabView stability).
            chatPath = []
            pagePaths = [:]
            selectedTab = sizeClass == .regular ? .inbox : features.first.map { .feature($0.id) }
        }
        // A channel stays open across a width change: the sidebar's selection on iPad, pushed in Chat on a phone.
        .onChange(of: sizeClass, initial: true) { _, width in
            switch (width, selectedTab) {
            case (.regular, .feature(.chat)?):
                selectedTab = chatPath.last.map { .channel($0) } ?? .inbox
            case (.regular, nil):
                selectedTab = .inbox
            case (_, .channel(let channel)?) where width != .regular:
                selectedTab = .feature(.chat)
                chatPath = [channel]
            default:
                break
            }
        }
        .onChange(of: features.map(\.id), initial: true) { _, ids in
            if case .feature(let activeID) = selectedTab, ids.contains(activeID) { return }
            if selectedTab == nil || !ids.contains(.chat) {
                selectedTab = ids.first.map { .feature($0) }
            }
        }
        .sheet(isPresented: $showingAccount) {
            AccountSheet(sessions: sessions) { scope in
                requestSignOut(scope)
            }
        }
        .sheet(isPresented: $showingCreateWorkspace) {
            CreateWorkspaceSheet(sessions: sessions)
        }
        .alert(Text(SharedWords.signOutEverywhere), isPresented: $confirmSignOut) {
            Button(role: .destructive) {
                Task { await sessions.signOut(.everywhere) }
            } label: {
                Text(SharedWords.signOutEverywhere)
            }
            .accessibilityIdentifier("account.confirmSignOutEverywhere")
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            Text(Words.signOutEverywhereDetail)
        }
        .confirmationDialog(
            Text(Words.unsentWillBeDeleted(sessions.active.unsentMessageCount)),
            isPresented: Binding(get: { signOutLosingUnsent != nil }, set: { if !$0 { signOutLosingUnsent = nil } }),
            titleVisibility: .visible, presenting: signOutLosingUnsent
        ) { scope in
            Button(role: .destructive) {
                Task { await sessions.signOut(scope) }
            } label: {
                Text(scope == .everywhere ? SharedWords.signOutEverywhere : Words.signOutThisDevice)
            }
            .accessibilityIdentifier("account.confirmSignOutLosingUnsent")
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: { scope in
            if scope == .everywhere { Text(Words.signOutEverywhereDetail) }
        }
        .purlayDimWhenInactive()
        // Notices from this server, asked for once the person is in a workspace (and registered again on each one).
        .task(id: ObjectIdentifier(model)) { await PushNotices.shared.start(for: model) }
        // A tapped notice's conversation, opened where any other conversation is.
        .onChange(of: sessions.requestedChannel, initial: true) { _, channel in
            guard let channel else { return }
            sessions.requestedChannel = nil
            showingDrawer = false
            openChannelInChat(channel)
        }
    }

    private func openChannelInChat(_ channelID: Uuid) {
        if sizeClass == .regular {
            selectedTab = .channel(channelID)
        } else {
            selectedTab = .feature(.chat)
            chatPath = [channelID]
        }
    }

    /// Whether the tab in front shows its root: the edge swipe opens the drawer only there, and is Back anywhere deeper.
    private var currentPathIsEmpty: Bool {
        switch selectedTab {
        case .feature(.chat): chatPath.isEmpty
        case .some(let tab): pagePaths[tab, default: []].isEmpty
        case nil: true
        }
    }

    private func pagePath(_ tab: ShellTab) -> Binding<[Uuid]> {
        Binding(get: { pagePaths[tab, default: []] }, set: { pagePaths[tab] = $0 })
    }

    /// A page of the workspace in its own navigation container, where a channel it opens is pushed, so Back returns to the
    /// page. On a phone its bar holds the workspaces and the account; on iPad the sidebar does.
    private func page(
        _ tab: ShellTab, chat: ChatFeature?, model: AppModel, @ViewBuilder root: () -> some View
    )
        -> some View
    {
        NavigationStack(path: pagePath(tab)) {
            root()
                .toolbar {
                    if sizeClass != .regular { rootToolbar }
                }
                .navigationDestination(for: Uuid.self) { channelID in
                    chat?.makeChannel(channelID)
                }
        }
        .id(ObjectIdentifier(model))
    }

    /// A sign-out with nothing unsent goes at once (everywhere asks first); one with unsent messages asks before deleting them.
    private func requestSignOut(_ scope: SignOutScope) {
        if WorkspaceShell.asksBeforeSigningOut(unsent: sessions.active.unsentMessageCount) {
            signOutLosingUnsent = scope
        } else if scope == .everywhere {
            confirmSignOut = true
        } else {
            Task { await sessions.signOut(.thisDevice) }
        }
    }

    /// Whether a sign-out must first say that unsent messages will be deleted.
    nonisolated static func asksBeforeSigningOut(unsent: Int) -> Bool { unsent > 0 }

    @ViewBuilder
    private func adaptiveShell(_ features: [any FeatureModule], model: AppModel) -> some View {
        if sizeClass == .regular, let chat = features.lazy.compactMap({ $0 as? ChatFeature }).first {
            sidebarShell(chat, model: model)
        } else {
            phoneShell(features, model: model)
        }
    }

    /// A phone, or an iPad window as narrow as one: the tab bar, with Chat's channel list as its first tab.
    private func phoneShell(_ features: [any FeatureModule], model: AppModel) -> some View {
        let chat = features.lazy.compactMap { $0 as? ChatFeature }.first
        return TabView(selection: $selectedTab) {
            ForEach(features, id: \.id) { feature in
                Tab(value: Optional(ShellTab.feature(feature.id))) {
                    NavigationStack(path: $chatPath) {
                        feature.makeRoot()
                            .toolbar { rootToolbar }
                    }
                    .id(ObjectIdentifier(model))
                } label: {
                    featureLabel(feature)
                        .accessibilityIdentifier("workspace.sidebar.\(feature.id.rawValue)")
                }
            }

            if chat != nil {
                pageTabs(chat: chat, model: model)
            }
        }
        .purlayAdaptiveTabShell()
    }

    /// iPad: the system's sidebar, with the pages on top and the channels under them in the sidebar's own sections, and the
    /// chosen one beside it at full width. Collapsed to the bar on top, the bar keeps the pages; the channels stay in the
    /// sidebar, and the person can arrange both.
    private func sidebarShell(_ chat: ChatFeature, model: AppModel) -> some View {
        TabView(selection: $selectedTab) {
            pageTabs(chat: chat, model: model)

            ForEach(chat.channelSections) { section in
                TabSection {
                    ForEach(section.channels, id: \.id) { channel in
                        Tab(value: Optional(ShellTab.channel(channel.id))) {
                            NavigationStack {
                                chat.makeChannel(channel.id, opensAtFound: false)
                            }
                            .id(ObjectIdentifier(model))
                        } label: {
                            Label {
                                Text(verbatim: channel.title)
                            } icon: {
                                Image(systemName: Self.symbol(of: channel))
                            }
                            .accessibilityIdentifier("chat.channel.\(channel.id.value)")
                        }
                        .badge(chat.badge(for: channel))
                        .customizationID("channel.\(channel.id.value)")
                        .defaultVisibility(.hidden, for: .tabBar)
                    }
                } header: {
                    Text(verbatim: section.title)
                }
                .customizationID("section.\(section.id)")
                .defaultVisibility(.hidden, for: .tabBar)
            }
        }
        .purlaySidebarTabShell()
        .tabViewCustomization($sidebarCustomization)
        .tabViewSidebarHeader { sidebarHeader(chat) }
        .tabViewSidebarBottomBar { sidebarAccount }
    }

    /// Inbox, Topics, Saved and Search: a phone's tabs after Chat, an iPad sidebar's first rows.
    @TabContentBuilder<ShellTab?>
    private func pageTabs(chat: ChatFeature?, model: AppModel) -> some TabContent<ShellTab?> {
        Tab(value: Optional(ShellTab.inbox)) {
            page(.inbox, chat: chat, model: model) {
                InboxView(model: model) { channelID in
                    pagePaths[.inbox] = [channelID]
                }
            }
        } label: {
            Label {
                Text(SharedWords.inbox)
            } icon: {
                Image(systemName: "tray")
                    .environment(\.symbolVariants, .none)
            }
        }
        .badge(model.attentionCount)
        .customizationID("page.inbox")

        Tab(value: Optional(ShellTab.topics)) {
            page(.topics, chat: chat, model: model) {
                OpenTopicsView(model: model) { channelID in
                    pagePaths[.topics] = [channelID]
                }
            }
        } label: {
            Label {
                Text(Words.topics)
            } icon: {
                Image(systemName: "text.bubble")
                    .environment(\.symbolVariants, .none)
            }
        }
        .customizationID("page.topics")

        Tab(value: Optional(ShellTab.saved)) {
            page(.saved, chat: chat, model: model) {
                SavedView(model: model) { channelID in
                    pagePaths[.saved] = [channelID]
                }
            }
        } label: {
            Label {
                Text(SharedWords.saved)
            } icon: {
                Image(systemName: "bookmark")
                    .environment(\.symbolVariants, .none)
            }
        }
        .customizationID("page.saved")

        Tab(value: Optional(ShellTab.search), role: .search) {
            page(.search, chat: chat, model: model) {
                SearchView(model: model) { channelID in
                    pagePaths[.search] = [channelID]
                }
            }
        } label: {
            Label {
                Text(SharedWords.search)
            } icon: {
                Image(systemName: "magnifyingglass")
                    .environment(\.symbolVariants, .none)
            }
        }
        .customizationID("page.search")
    }

    /// The sidebar's head: the workspace, which opens the workspaces, and what can be started in it.
    private func sidebarHeader(_ chat: ChatFeature) -> some View {
        HStack(spacing: Spacing.space2) {
            if let workspace = sessions.active.workspace {
                Button {
                    showingDrawer = true
                } label: {
                    HStack(spacing: Spacing.space1) {
                        Text(verbatim: workspace.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Brand.ink)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Brand.quietInk(contrast))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Words.switchWorkspace(workspace.name)))
                .accessibilityIdentifier("workspace.switcher")
                .disabled(sessions.isChangingSession)
            }
            Spacer(minLength: 0)
            chat.makeComposeMenu()
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
        }
        .padding(.horizontal, Spacing.space2)
    }

    /// The person, at the sidebar's foot: their account, and whether Deep Work is on.
    private var sidebarAccount: some View {
        Button {
            showingAccount = true
        } label: {
            HStack(spacing: Spacing.space3) {
                accountAvatarLabel
                    .frame(width: 32, height: 32)
                    .background(Brand.surface200, in: Circle())
                Text(verbatim: sessions.active.me?.user.displayName ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The sidebar's own ground under it, so the channels scrolling by do not show through the person's name.
        .background(Brand.navSurface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Divider().overlay(Brand.hairline(contrast))
        }
        .accessibilityLabel(Text(Words.account))
        .accessibilityIdentifier("account.menu")
        .disabled(sessions.isChangingSession)
    }

    /// A channel's symbol in the sidebar: a lock for a private one, a person for a direct message, a number sign otherwise.
    private static func symbol(of channel: Channel) -> String {
        switch channel.type {
        case .private: "lock"
        case .directMessage: "person"
        default: "number"
        }
    }

    /// With no destination to show, what stands in its place is the screen `RootScreen` decides for the account: two-step
    /// verification to set up, no workspace at all, or a workspace whose server runs no module this build draws.
    private func empty(_ model: AppModel) -> some View {
        NavigationStack {
            Group {
                switch RootScreen(model) {
                case .twoFactorRequired:
                    ContentUnavailableView {
                        Label {
                            Text(SharedWords.twoStepVerificationRequired)
                        } icon: {
                            Image(systemName: "lock.shield")
                        }
                    } actions: {
                        if let destination = model.twoFactorSetupURL {
                            Button {
                                openURL(destination)
                            } label: {
                                Text(Words.setUpTwoStepVerification)
                            }
                            .purlayButton(.primary)
                        }
                        Button {
                            Task { await RootActions.refreshAccount(model) }
                        } label: {
                            Text(SharedWords.refresh)
                        }
                        .purlayButton(.secondary)
                        .accessibilityIdentifier("workspace.refreshAccount")
                    }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active {
                            Task { await RootActions.refreshAccount(model) }
                        }
                    }
                case .noWorkspace:
                    ContentUnavailableView {
                        Label {
                            Text(Words.noWorkspaces)
                        } icon: {
                            Image(systemName: "person.2")
                        }
                    } actions: {
                        Button {
                            showingCreateWorkspace = true
                        } label: {
                            Text(Words.createWorkspace)
                        }
                        .purlayButton(.primary)
                        if let web = model.webFrontDoor {
                            Button {
                                openURL(web)
                            } label: {
                                Text(Words.openOnTheWeb)
                            }
                            .purlayButton(.secondary)
                        }
                        Button {
                            Task { await RootActions.reload(model) }
                        } label: {
                            Text(SharedWords.refresh)
                        }
                        .purlayButton(.secondary)
                        .accessibilityIdentifier("workspace.reload")
                    }
                    .accessibilityIdentifier("workspace.emptyMemberships")
                    .navigationTitle(Text(SharedWords.workspace))
                case .busy, .problem, .signIn, .ready:
                    ContentUnavailableView {
                        Label {
                            Text(Words.noWorkspaceModules)
                        } icon: {
                            Image(systemName: "square.grid.2x2")
                        }
                    }
                    .accessibilityIdentifier("workspace.emptyModules")
                    .navigationTitle(Text(SharedWords.workspace))
                }
            }
            .purlayCanvas()
            .toolbar { rootToolbar }
        }
    }

    private func featureLabel(_ feature: any FeatureModule) -> some View {
        Label {
            Text(feature.title)
        } icon: {
            Image(systemName: feature.systemImage)
                // Drawn in outline like the other tabs: filled, five black glyphs outweigh the list above them.
                .environment(\.symbolVariants, .none)
        }
    }

    /// The bar's two standing controls, each in the bar's own round glass and so the size of every other control in it:
    /// the workspace on its accent, which opens the drawer, and the person, who opens their account.
    @ToolbarContentBuilder
    private var rootToolbar: some ToolbarContent {
        if let workspace = sessions.active.workspace {
            ToolbarItem(placement: .topBarLeading) {
                drawerTriggerButton(workspace: workspace)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if sessions.isSigningOut {
                ProgressView()
                    .accessibilityLabel(Text(Words.signingOut))
                    .accessibilityIdentifier("account.signingOut")
            } else {
                Button {
                    showingAccount = true
                } label: {
                    accountAvatarLabel
                }
                .accessibilityLabel(Text(Words.account))
                .accessibilityIdentifier("account.menu")
                .disabled(sessions.isChangingSession)
            }
        }
    }

    private func drawerTriggerButton(workspace: Workspace) -> some View {
        let choices = sessions.choices
        let activeLabel =
            choices.contains { $0.id != workspace.id && $0.name == workspace.name }
            ? String(localized: Words.workspaceWithAddress(workspace.name, workspace.slug)) : workspace.name
        return Button {
            showingDrawer = true
        } label: {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(Brand.ink)
        }
        .accessibilityLabel(Text(Words.switchWorkspace(activeLabel)))
        .accessibilityIdentifier("workspace.switcher")
        .disabled(sessions.isChangingSession)
    }

    @ViewBuilder
    private var accountAvatarLabel: some View {
        if let user = sessions.active.me?.user {
            let parts = user.displayName.split(whereSeparator: { $0.isWhitespace })
            let text =
                parts.count >= 2
                ? String([parts.first?.first, parts.last?.first].compactMap { $0 }).uppercased()
                : String(user.displayName.prefix(1)).uppercased()
            Text(verbatim: text.isEmpty ? "?" : text)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Brand.ink)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(sessions.active.deepWorkEnds != nil ? Brand.warning : Brand.success)
                        .frame(width: 9, height: 9)
                        .offset(x: 9, y: 5)
                }
        } else {
            Image(systemName: "person.crop.circle")
                .foregroundStyle(Brand.quietInk(contrast))
        }
    }
}
