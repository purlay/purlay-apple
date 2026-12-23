import FeatureChat
import FeatureProjects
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
        onNewWorkspace: (@MainActor () -> Void)? = nil,
        onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)? = nil
    ) -> [any FeatureModule] {
        guard let workspace = model.workspace else { return [] }
        var modules: [any FeatureModule] = [
            ChatFeature(
                model: model, workspace: workspace.id, title: Words.chat, words: Words.chatStrings,
                onOpenChannel: onOpenChannel, onNewWorkspace: onNewWorkspace,
                onOpenWorkItemReference: onOpenWorkItemReference)
        ]
        var allowed: Set<ModuleID> = ChatFeature.isAvailable(model: model, workspace: workspace.id) ? [.chat] : []
        if model.projectsAvailable {
            modules.append(ProjectsFeature(model: model))
            allowed.insert(.projects)
        }
        let registry = ModuleRegistry(modules)
        return registry.enabled(allowed: allowed)
    }
}

struct WorkspaceShell: View {
    enum ShellTab: Hashable {
        case feature(ModuleID)
        case inbox
        case topics
        case reminders
        case scheduled
        case drafts
        case saved
        case search
        /// A channel picked in an iPad's sidebar; on a phone the same channel is pushed in Chat.
        case channel(Uuid)
        /// A Projects section picked in an iPad's sidebar.
        case project(ProjectSection)
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedTab: ShellTab? = .feature(.chat)
    /// The tab that was in front when the workspace changed, kept until the new workspace says whether it has it: its Chat
    /// arrives only once it has loaded, and its Projects may come first.
    @State private var tabAfterSwitch: ShellTab?
    @State private var projectSection: ProjectSection = .overview
    /// The channel pushed in Chat on a phone. On iPad the channel is the sidebar's selection instead, and either becomes the
    /// other when the width changes, so a channel stays open.
    @State private var chatPath: [Uuid] = []
    /// What the person arranged in the iPad sidebar (sections hidden from the bar, order), kept on this device.
    @AppStorage("workspace.sidebar") private var sidebarCustomization = TabViewCustomization()
    /// The channel a page (inbox, topics, saved, search) has opened on top of itself, so Back returns to that page.
    @State private var pageChannels: [ShellTab: Uuid] = [:]
    @State private var showingDrawer = false
    @State private var showingAccount = false
    @State private var showingCreateWorkspace = false
    @State private var showingCreateProject = false
    @State private var utilitySheet: WorkspaceUtilityPage?
    @State private var showingNewMessage = false
    @State private var newWorkItem: NewWorkItemRequest?
    let sessions: WorkspaceSessions

    var body: some View {
        let model = sessions.active
        let features = WorkspaceDestinations.features(
            for: model,
            onOpenChannel: { channelID in openChannelInChat(channelID) },
            onNewWorkspace: { showingCreateWorkspace = true },
            onOpenWorkItemReference: { target in openWorkItemReference(target, in: model) })

        ZStack(alignment: .leading) {
            Group {
                if features.isEmpty {
                    empty(model)
                } else {
                    adaptiveShell(features, model: model)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                ConnectionStatusBar(
                    status: model.connection,
                    degradedCount: model.degraded.count,
                    isRateLimited: isRateLimited(model),
                    onRetry: {
                        model.retryDegraded()
                        Task { await model.reloadChannels() }
                    }
                )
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
                    onOpenAccount: { showingAccount = true },
                    openProjectSection: Self.drawerSelection(tab: selectedTab, projectSection: projectSection),
                    onSelectProjectSection: { section in
                        openProjectSection(section)
                    },
                    onCreateProject: { showingCreateProject = true },
                    onOpenUtility: { page in utilitySheet = page },
                    onOpenChannel: { channelID in openChannelInChat(channelID) }
                )
                .zIndex(20)
            }
        }
        .focusedSceneValue(\.workspaceCommands, commandActions(features, model: model))
        // The iPad's sidebar lists the projects from the start, not once a Projects screen has asked for them.
        .task(id: SidebarProjectsLoad(model: ObjectIdentifier(model), lists: listsProjectsInSidebar(model))) {
            guard listsProjectsInSidebar(model) else { return }
            await model.reloadProjects()
        }
        .onChange(of: ObjectIdentifier(model)) { _, _ in
            // Reset navigation before the workspace's tabs change (iOS 27 TabView stability).
            chatPath = []
            pageChannels = [:]
            projectSection = .overview
            // The same tab in the new workspace when it has it, else Chat.
            let wanted = WorkspaceShell.carriedAcrossSwitch(selectedTab)
            let regular = sizeClass == .regular
            let tab = WorkspaceShell.tab(keeping: wanted, available: features.map(\.id), regular: regular)
            selectedTab = tab
            tabAfterSwitch = tab == wanted || model.phase == .ready ? nil : wanted
        }
        // A channel stays open across a width change: the sidebar's selection on iPad, pushed in Chat on a phone.
        .onChange(of: sizeClass, initial: true) { _, width in
            switch (width, selectedTab) {
            case (.regular, .feature(.chat)?):
                selectedTab = chatPath.last.map { .channel($0) } ?? .inbox
            case (.regular, .feature(.projects)?):
                selectedTab = .project(projectSection)
            case (.regular, nil):
                selectedTab = .inbox
            case (_, .channel(let channel)?) where width != .regular:
                selectedTab = .feature(.chat)
                chatPath = [channel]
            case (_, .project(let section)?) where width != .regular:
                projectSection = section
                selectedTab = model.projectsAvailable ? .feature(.projects) : .feature(.chat)
            default:
                break
            }
        }
        .onChange(of: features.map(\.id), initial: true) { _, ids in
            if let wanted = tabAfterSwitch {
                let tab = WorkspaceShell.tab(keeping: wanted, available: ids, regular: sizeClass == .regular)
                selectedTab = tab
                if tab == wanted || model.phase == .ready { tabAfterSwitch = nil }
                return
            }
            if case .feature(let activeID) = selectedTab, ids.contains(activeID) { return }
            if selectedTab == nil || !ids.contains(.chat) {
                selectedTab = ids.first.map { .feature($0) }
            }
        }
        .onChange(of: selectedTab) { _, tab in
            if case .project(let section) = tab {
                projectSection = section
            }
        }
        .onChange(of: projectSection) { _, next in
            if sizeClass == .regular, case .project = selectedTab {
                selectedTab = .project(next)
            }
        }
        .sheet(isPresented: $showingAccount) {
            AccountSheet(sessions: sessions) { scope in
                Task { await sessions.signOut(scope) }
            }
        }
        .sheet(isPresented: $showingCreateWorkspace) {
            CreateWorkspaceSheet(sessions: sessions)
        }
        .sheet(isPresented: $showingCreateProject) {
            CreateProjectSheet(model: model) { created in
                openProjectSection(.project(created.id))
            }
        }
        .sheet(isPresented: $showingNewMessage) {
            features.lazy.compactMap { $0 as? ChatFeature }.first?.makeNewMessageSheet()
        }
        .sheet(item: $newWorkItem) { request in
            CreateWorkItemSheet(model: model, defaultProjectID: request.project)
        }
        .sheet(item: $utilitySheet) { page in
            utilitySheetView(page, chat: features.lazy.compactMap { $0 as? ChatFeature }.first, model: model)
        }
        .sheet(isPresented: compactWorkItemBinding(model: model)) {
            if let item = model.selectedWorkItem {
                WorkItemDetailView(model: model, item: item) {
                    model.selectedWorkItem = nil
                }
            }
        }
        .inspector(isPresented: regularWorkItemBinding(model: model)) {
            if let item = model.selectedWorkItem {
                WorkItemDetailView(model: model, item: item) {
                    model.selectedWorkItem = nil
                }
                .inspectorColumnWidth(min: 340, ideal: 420, max: 500)
            }
        }
        .purlayDimWhenInactive()
        .purlayAnimation(.snappy, value: projectSection)
        // Notices from this server, asked for once the person is in a workspace (and registered again on each one).
        .task(id: ObjectIdentifier(model)) { await PushNotices.shared.start(for: model) }
        // A tapped notice's conversation, opened where any other conversation is.
        .onChange(of: sessions.requestedChannel, initial: true) { _, channel in
            guard let channel else { return }
            sessions.requestedChannel = nil
            showingDrawer = false
            utilitySheet = nil
            openChannelInChat(channel)
        }
        .onChange(of: sessions.requestedProjectSection, initial: true) { _, section in
            guard let section, model.projectsAvailable else { return }
            sessions.requestedProjectSection = nil
            showingDrawer = false
            utilitySheet = nil
            openProjectSection(section)
        }
        .onChange(of: sessions.requestedWorkItem, initial: true) { _, target in
            guard let target, model.projectsAvailable else { return }
            sessions.requestedWorkItem = nil
            showingDrawer = false
            utilitySheet = nil
            openWorkItemReference(target, in: model)
        }
    }

    private func isRateLimited(_ model: AppModel) -> Bool {
        if case .problem(.rateLimited) = model.phase { return true }
        return false
    }

    private func compactWorkItemBinding(model: AppModel) -> Binding<Bool> {
        Binding(
            get: { sizeClass != .regular && model.selectedWorkItem != nil },
            set: { if !$0 { model.selectedWorkItem = nil } }
        )
    }

    private func regularWorkItemBinding(model: AppModel) -> Binding<Bool> {
        Binding(
            get: { sizeClass == .regular && model.selectedWorkItem != nil },
            set: { if !$0 { model.selectedWorkItem = nil } }
        )
    }

    private func openChannelInChat(_ channelID: Uuid) {
        if sizeClass == .regular {
            selectedTab = .channel(channelID)
        } else {
            selectedTab = .feature(.chat)
            chatPath = [channelID]
        }
    }

    private func openProjectSection(_ section: ProjectSection) {
        projectSection = section
        if sizeClass == .regular {
            selectedTab = .project(section)
        } else {
            selectedTab = .feature(.projects)
        }
    }

    private func openWorkItemReference(_ target: WorkItemReferenceHit.Target, in model: AppModel) {
        guard model.projectsAvailable else { return }
        model.closeThread()
        Task {
            switch target {
            case .key(let key):
                await model.openWorkItem(key: key)
            case .itemID(let id):
                if let uuid = Uuid(id) {
                    await model.openWorkItem(id: uuid)
                }
            }
        }
    }

    /// Whether the tab in front shows its root: the edge swipe opens the drawer only there, and is Back anywhere deeper.
    private var currentPathIsEmpty: Bool {
        switch selectedTab {
        case .feature(.chat): chatPath.isEmpty
        case .some(let tab): pageChannels[tab] == nil
        case nil: true
        }
    }

    private func pageChannel(_ tab: ShellTab) -> Binding<Uuid?> {
        Binding(get: { pageChannels[tab] }, set: { pageChannels[tab] = $0 })
    }

    /// A page of the workspace in its own navigation container, where a channel it opens is pushed, so Back returns to the
    /// page. On a phone its bar holds the workspaces and the account; on iPad the sidebar does.
    ///
    /// The stack is not bound to a path: on iPad a channel carries the thread's inspector, and iOS 27 shows a blank page for a
    /// view with an inspector that a bound path pushed.
    private func page(
        _ tab: ShellTab, chat: ChatFeature?, model: AppModel, @ViewBuilder root: () -> some View
    )
        -> some View
    {
        NavigationStack {
            root()
                .toolbar {
                    if sizeClass != .regular { workspaceItem }
                }
                .purlayAvatarToolbar {
                    if sizeClass != .regular { accountItem }
                }
                .navigationDestination(item: pageChannel(tab)) { channelID in
                    chat?.makeChannel(channelID)
                }
        }
        .id(ObjectIdentifier(model))
    }

    /// What of the tab in front can go to another workspace: a channel or a project belongs to the one it was in, so its page
    /// (Inbox, or Projects' overview) goes instead.
    nonisolated static func carriedAcrossSwitch(_ tab: ShellTab?) -> ShellTab? {
        switch tab {
        case .channel?: .inbox
        case .project(.project)?: .project(.overview)
        default: tab
        }
    }

    /// The tab a workspace shows: `current` when the workspace has it, else Chat (on iPad its Inbox, as Chat is the sidebar
    /// there), else its first module.
    nonisolated static func tab(keeping current: ShellTab?, available ids: [ModuleID], regular: Bool) -> ShellTab? {
        let chat = ids.contains(.chat)
        switch current {
        case .feature(let id)? where ids.contains(id):
            return current
        case .inbox?, .topics?, .reminders?, .scheduled?, .drafts?, .saved?, .search?, .channel?:
            if chat { return current }
        case .project?:
            if regular, ids.contains(.projects) { return current }
        case .feature?, nil:
            break
        }
        if chat { return regular ? .inbox : .feature(.chat) }
        return ids.first.map { .feature($0) }
    }

    /// What ⌘N makes in the tab in front: in Projects an item, in the project on screen if one is; elsewhere a message.
    nonisolated static func newCommand(
        in tab: ShellTab?, projectSection: ProjectSection, chat: Bool, projects: Bool
    ) -> NewCommand? {
        let inProjects: ProjectSection? =
            switch tab {
            case .project(let section)?: section
            case .feature(.projects)?: projectSection
            default: nil
            }
        if projects, let inProjects {
            if case .project(let id) = inProjects { return .workItem(project: id) }
            return .workItem(project: nil)
        }
        if chat { return .message }
        return projects ? .workItem(project: nil) : nil
    }

    /// Whether the projects are loaded for the sidebar: only an iPad's has a row for each.
    nonisolated static func listsProjectsInSidebar(regular: Bool, projectsAvailable: Bool) -> Bool {
        regular && projectsAvailable
    }

    /// The Projects section the drawer marks as open: the one on screen, and only while Projects is the tab in front, so a
    /// project left behind is not marked while the person is in Chat.
    nonisolated static func drawerSelection(tab: ShellTab?, projectSection: ProjectSection) -> ProjectSection? {
        tab == .feature(.projects) ? projectSection : nil
    }

    private func listsProjectsInSidebar(_ model: AppModel) -> Bool {
        Self.listsProjectsInSidebar(regular: sizeClass == .regular, projectsAvailable: model.projectsAvailable)
    }

    /// The keyboard's commands for this workspace, read by the scene's menus (`WorkspaceCommands`).
    private func commandActions(_ features: [any FeatureModule], model: AppModel) -> WorkspaceCommandActions {
        let chat = features.contains { $0.id == .chat }
        let projects = model.projectsAvailable
        let places = WorkspacePlace.allCases.filter { $0 == .projects ? projects : chat }
        return WorkspaceCommandActions(
            newCommand: Self.newCommand(
                in: selectedTab, projectSection: projectSection, chat: chat, projects: projects),
            canCreateProject: projects,
            places: places,
            makeNew: { command in
                switch command {
                case .message: showingNewMessage = true
                case .workItem(let project):
                    // A new request has a new id and would replace the open sheet, dropping what was typed in it.
                    if newWorkItem == nil { newWorkItem = NewWorkItemRequest(project: project) }
                }
            },
            createProject: { showingCreateProject = true },
            open: { place in open(place) }
        )
    }

    private func open(_ place: WorkspacePlace) {
        showingDrawer = false
        switch place {
        case .inbox: selectedTab = .inbox
        case .openQuestions:
            // A page of the sidebar on iPad; on a phone, whose tab bar has no room for it, the drawer's sheet.
            if sizeClass == .regular { selectedTab = .topics } else { utilitySheet = .topics }
        case .projects: openProjectSection(.overview)
        case .saved: selectedTab = .saved
        case .search: selectedTab = .search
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

    /// A phone, or an iPad window as narrow as one: the tab bar with Chat, Inbox, Projects, Saved and Search.
    private func phoneShell(_ features: [any FeatureModule], model: AppModel) -> some View {
        let chat = features.lazy.compactMap { $0 as? ChatFeature }.first
        return TabView(selection: $selectedTab) {
            if let chat {
                Tab(value: Optional(ShellTab.feature(.chat))) {
                    NavigationStack(path: $chatPath) {
                        chat.makeRoot()
                            .toolbar { workspaceItem }
                            .purlayAvatarToolbar { accountItem }
                    }
                    .id(ObjectIdentifier(model))
                } label: {
                    featureLabel(chat)
                        .accessibilityIdentifier("workspace.sidebar.\(chat.id.rawValue)")
                }

                Tab(value: Optional(ShellTab.inbox)) {
                    page(.inbox, chat: chat, model: model) {
                        InboxView(model: model) { channelID in
                            pageChannels[.inbox] = channelID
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
            }

            if model.projectsAvailable {
                Tab(value: Optional(ShellTab.feature(.projects))) {
                    NavigationStack {
                        ProjectsRootView(
                            model: model,
                            section: $projectSection,
                            onCreateProject: { showingCreateProject = true },
                            onOpenInspector: { item in model.selectedWorkItem = item }
                        )
                        .toolbar { workspaceItem }
                        .purlayAvatarToolbar { accountItem }
                    }
                    .id(ObjectIdentifier(model))
                } label: {
                    Label {
                        Text(ProjectsWords.projects)
                    } icon: {
                        Image(systemName: "folder.badge.gearshape")
                            .environment(\.symbolVariants, .none)
                    }
                    .accessibilityIdentifier("workspace.sidebar.projects")
                }
            }

            if chat != nil {
                Tab(value: Optional(ShellTab.saved)) {
                    page(.saved, chat: chat, model: model) {
                        SavedView(model: model) { channelID in
                            pageChannels[.saved] = channelID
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
                            pageChannels[.search] = channelID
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
        }
        .purlayAdaptiveTabShell()
    }

    /// iPad: the system's sidebar with Chat pages, Projects sections, and joined Channels & DMs.
    private func sidebarShell(_ chat: ChatFeature, model: AppModel) -> some View {
        TabView(selection: $selectedTab) {
            sidebarPageTabs(chat: chat, model: model)

            if model.projectsAvailable {
                TabSection {
                    projectSidebarTab(.overview, title: ProjectsWords.overview, symbol: "square.grid.2x2", model: model)
                        .customizationID("project.overview")
                    projectSidebarTab(.myWork, title: ProjectsWords.myWork, symbol: "checklist", model: model)
                        .customizationID("project.myWork")
                    projectSidebarTab(.noProject, title: ProjectsWords.noProject, symbol: "tray", model: model)
                        .customizationID("project.noProject")

                    ForEach(model.activeProjects, id: \.id) { project in
                        Tab(value: Optional(ShellTab.project(.project(project.id)))) {
                            NavigationStack {
                                ProjectsRootView(
                                    model: model,
                                    section: $projectSection,
                                    onCreateProject: { showingCreateProject = true },
                                    onOpenInspector: { item in model.selectedWorkItem = item }
                                )
                            }
                            .id(ObjectIdentifier(model))
                        } label: {
                            Label {
                                Text(verbatim: "\(project.key) · \(project.name)")
                            } icon: {
                                Image(systemName: "folder")
                            }
                        }
                        .customizationID("project.\(project.id.value)")
                        .defaultVisibility(.hidden, for: .tabBar)
                    }
                } header: {
                    Text(ProjectsWords.projects)
                }
                .customizationID("section.projects")
                .defaultVisibility(.hidden, for: .tabBar)
            }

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
        .tabViewSidebarHeader {
            sidebarHeader(chat, model: model)
                .environment(\.colorScheme, colorScheme)
                .id(colorScheme)
        }
        .tabViewSidebarBottomBar {
            sidebarAccount
                .environment(\.colorScheme, colorScheme)
                .id(colorScheme)
        }
    }

    private func projectSidebarTab(
        _ section: ProjectSection,
        title: LocalizedStringResource,
        symbol: String,
        model: AppModel
    ) -> some TabContent<ShellTab?> {
        Tab(value: Optional(ShellTab.project(section))) {
            NavigationStack {
                ProjectsRootView(
                    model: model,
                    section: $projectSection,
                    onCreateProject: { showingCreateProject = true },
                    onOpenInspector: { item in model.selectedWorkItem = item }
                )
            }
            .id(ObjectIdentifier(model))
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .environment(\.symbolVariants, .none)
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
    }

    @TabContentBuilder<ShellTab?>
    private func sidebarPageTabs(chat: ChatFeature?, model: AppModel) -> some TabContent<ShellTab?> {
        Tab(value: Optional(ShellTab.inbox)) {
            page(.inbox, chat: chat, model: model) {
                InboxView(model: model) { channelID in
                    pageChannels[.inbox] = channelID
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
                    pageChannels[.topics] = channelID
                }
            }
        } label: {
            Label {
                Text(Words.openQuestions)
            } icon: {
                Image(systemName: "text.bubble")
                    .environment(\.symbolVariants, .none)
            }
        }
        .customizationID("page.topics")

        if model.supportsReminders {
            Tab(value: Optional(ShellTab.reminders)) {
                page(.reminders, chat: chat, model: model) {
                    RemindersView(model: model) { channelID in
                        pageChannels[.reminders] = channelID
                    }
                }
            } label: {
                Label {
                    Text(Words.reminders)
                } icon: {
                    Image(systemName: "bell.badge")
                        .environment(\.symbolVariants, .none)
                }
            }
            .badge(model.reminderItems.count)
            .customizationID("page.reminders")
        }

        if model.supportsScheduling {
            Tab(value: Optional(ShellTab.scheduled)) {
                page(.scheduled, chat: chat, model: model) {
                    ScheduledMessagesView(model: model) { channelID in
                        pageChannels[.scheduled] = channelID
                    }
                }
            } label: {
                Label {
                    Text(Words.scheduledMessages)
                } icon: {
                    Image(systemName: "clock")
                        .environment(\.symbolVariants, .none)
                }
            }
            .badge(model.scheduledItems.count)
            .customizationID("page.scheduled")
        }

        Tab(value: Optional(ShellTab.drafts)) {
            page(.drafts, chat: chat, model: model) {
                DraftsView(model: model) { channelID in
                    pageChannels[.drafts] = channelID
                }
            }
        } label: {
            Label {
                Text(Words.drafts)
            } icon: {
                Image(systemName: "square.and.pencil")
                    .environment(\.symbolVariants, .none)
            }
        }
        .badge(model.draftCount)
        .customizationID("page.drafts")

        Tab(value: Optional(ShellTab.saved)) {
            page(.saved, chat: chat, model: model) {
                SavedView(model: model) { channelID in
                    pageChannels[.saved] = channelID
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
                    pageChannels[.search] = channelID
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

    private func utilitySheetView(_ page: WorkspaceUtilityPage, chat: ChatFeature?, model: AppModel) -> some View {
        NavigationStack {
            Group {
                switch page {
                case .topics:
                    OpenTopicsView(model: model) { channelID in
                        utilitySheet = nil
                        openChannelInChat(channelID)
                    }
                case .reminders:
                    RemindersView(model: model) { channelID in
                        utilitySheet = nil
                        openChannelInChat(channelID)
                    }
                case .scheduled:
                    ScheduledMessagesView(model: model) { channelID in
                        utilitySheet = nil
                        openChannelInChat(channelID)
                    }
                case .drafts:
                    DraftsView(model: model) { channelID in
                        utilitySheet = nil
                        openChannelInChat(channelID)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { utilitySheet = nil }
                }
            }
        }
        .presentationDetents([.large])
    }

    /// The sidebar's head: the workspace switcher with full breathing room, plus a single compact create menu.
    private func sidebarHeader(_ chat: ChatFeature, model: AppModel) -> some View {
        let newProjectTitle: LocalizedStringResource? = model.projectsAvailable ? ProjectsWords.newProject : nil
        let createProjectAction: (@MainActor () -> Void)? =
            model.projectsAvailable ? { @MainActor in showingCreateProject = true } : nil
        return HStack(spacing: Spacing.space2) {
            if let workspace = sessions.active.workspace {
                workspaceSwitchButton(workspace)
            }
            Spacer(minLength: Spacing.space1)
            chat.makeComposeMenu(
                newProjectTitle: newProjectTitle,
                onCreateProject: createProjectAction
            )
            .labelStyle(.iconOnly)
            .font(.body.weight(.medium))
        }
        .padding(.horizontal, Spacing.space2)
    }

    private func workspaceSwitchButton(_ workspace: Workspace) -> some View {
        Button {
            showingDrawer = true
        } label: {
            HStack(spacing: Spacing.space1_5) {
                Text(verbatim: workspace.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Brand.color(Colors.ink, in: colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        Brand.color(contrast == .increased ? Colors.ink : Colors.inkMuted, in: colorScheme)
                    )
            }
            .frame(minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .layoutPriority(1)
        .accessibilityLabel(Text(Words.switchWorkspace(workspace.name)))
        .accessibilityIdentifier("workspace.switcher")
        .disabled(sessions.isChangingSession)
    }

    /// The person, at the sidebar's foot: their account, and whether Deep Work is on.
    private var sidebarAccount: some View {
        let ink = Brand.color(Colors.ink, in: colorScheme)
        let cardFill = Brand.color(Colors.tableSurface, in: colorScheme)
        let border = Brand.color(contrast == .increased ? Colors.borderStrong : Colors.tableBorder, in: colorScheme)

        return Button {
            showingAccount = true
        } label: {
            HStack(spacing: Spacing.space3) {
                accountAvatarLabel(ringBackground: cardFill, size: 32, scheme: colorScheme)
                    .frame(width: 32, height: 32)
                Text(verbatim: sessions.active.me?.user.displayName ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, Spacing.space2)
            .frame(minHeight: Size.sizeTouch)
            .background(cardFill.opacity(0.94), in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(border, lineWidth: Stroke.strokeHairline)
                    .allowsHitTesting(false)
            }
            .purlayTokenShadow(Shadows.shadowCard, intensity: 0.45)
            .contentShape(.capsule)
        }
        // Not .plain: in the sidebar's bottom bar the system keeps a plain button from VoiceOver.
        .buttonStyle(.borderless)
        .hoverEffect(.highlight)
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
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
            .toolbar { workspaceItem }
            .purlayAvatarToolbar { accountItem }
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

    /// The first of the bar's two standing controls: the workspace, which opens the drawer.
    @ToolbarContentBuilder
    private var workspaceItem: some ToolbarContent {
        if let workspace = sessions.active.workspace {
            ToolbarItem(placement: .topBarLeading) {
                drawerTriggerButton(workspace: workspace)
            }
        }
    }

    /// The second: the person, who opens their account.
    private var accountItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if sessions.isSigningOut {
                ProgressView()
                    .accessibilityLabel(Text(Words.signingOut))
                    .accessibilityIdentifier("account.signingOut")
            } else {
                Button {
                    showingAccount = true
                } label: {
                    accountAvatarLabel(size: 36, scheme: colorScheme)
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
                .font(.body.weight(.medium))
                .foregroundStyle(Brand.color(Colors.ink, in: colorScheme))
        }
        .hoverEffect(.highlight)
        .accessibilityLabel(Text(Words.switchWorkspace(activeLabel)))
        .accessibilityIdentifier("workspace.switcher")
        .disabled(sessions.isChangingSession)
    }

    @ViewBuilder
    private func accountAvatarLabel(
        ringBackground: Color = Brand.surface100,
        size: CGFloat = 36,
        scheme: ColorScheme? = nil
    ) -> some View {
        let effectiveScheme = scheme ?? colorScheme
        let resolvedInk = Brand.color(Colors.ink, in: effectiveScheme)
        let resolvedBorder = Brand.color(
            contrast == .increased ? Colors.borderStrong : Colors.borderSubtle,
            in: effectiveScheme
        )
        let resolvedStatus = Brand.color(
            sessions.active.deepWorkEnds != nil ? Colors.warning : Colors.success,
            in: effectiveScheme
        )
        let resolvedMuted = Brand.color(
            contrast == .increased ? Colors.ink : Colors.inkMuted,
            in: effectiveScheme
        )

        if let user = sessions.active.me?.user {
            let resolvedAvatar = Brand.avatar(for: user.id.value, in: effectiveScheme)
            let parts = user.displayName.split(whereSeparator: { $0.isWhitespace })
            let text =
                parts.count >= 2
                ? String([parts.first?.first, parts.last?.first].compactMap { $0 }).uppercased()
                : String(user.displayName.prefix(1)).uppercased()
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(resolvedAvatar)
                    .frame(width: size, height: size)
                    .overlay {
                        Circle()
                            .strokeBorder(resolvedBorder, lineWidth: Stroke.strokeHairline)
                    }
                    .overlay {
                        Text(verbatim: text.isEmpty ? "?" : text)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(resolvedInk)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                Circle()
                    .fill(resolvedStatus)
                    .frame(width: 9.5, height: 9.5)
                    .overlay {
                        Circle().strokeBorder(ringBackground, lineWidth: 1.5)
                    }
            }
        } else {
            Image(systemName: "person.crop.circle")
                .foregroundStyle(resolvedMuted)
        }
    }
}

/// The item ⌘N asked for, and the project it is made in (none outside one).
private struct NewWorkItemRequest: Identifiable {
    let id = UUID()
    let project: Uuid?
}

/// When the sidebar's projects are loaded again: for another workspace, or once the sidebar comes to list them.
private struct SidebarProjectsLoad: Hashable {
    let model: ObjectIdentifier
    let lists: Bool
}
