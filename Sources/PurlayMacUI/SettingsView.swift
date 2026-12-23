#if os(macOS)
import AppKit
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// "Copy diagnostics": versions, the connection and the last problems by code onto the pasteboard. Nothing is sent anywhere.
@MainActor
public enum DiagnosticsPasteboard {
    public static func copy(_ model: AppModel) {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let system = "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.diagnostics(system: system), forType: .string)
    }
}

/// Device preferences alongside role-aware entry points to server-owned settings.
public struct SettingsView: View {
    let model: AppModel
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @AppStorage("messages.compact") private var compact = false
    @AppStorage("messages.timestamps") private var timestamps = false
    @AppStorage("composer.hints") private var hints = true
    @AppStorage("sidebar.translucent") private var translucentSidebar = true
    @AppStorage(LiquidGlass.key) private var liquidGlass = true
    @State private var copied = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var navNamespace

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        HStack(spacing: 0) {
            settingsSidebar
            Rectangle()
                .fill(Brand.navBorder)
                .frame(width: Stroke.strokeHairline)
            page
                .id(model.settingsPage)
                .transition(.opacity.combined(with: .offset(y: 4)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    Brand.surface100
                        .contentShape(.rect)
                        .onTapGesture { PurlayFocus.clear() }
                }
        }
        .frame(minWidth: 760, idealWidth: 840, minHeight: 540, idealHeight: 600)
        .background(Brand.surface100)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: model.settingsPage)
        .modifier(AppearancePreference())
        .onAppear {
            model.refreshLoginItem()
            validateSelection()
        }
        .onChange(of: model.availableSettingsPages) { _, _ in validateSelection() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginItem()
        }
    }

    private var settingsSidebar: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: Spacing.space4) {
                ForEach(SettingsPage.Group.allCases, id: \.self) { group in
                    let pages = model.availableSettingsPages.filter { $0.group == group }
                    if !pages.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.space0_5) {
                            Text(group.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Brand.inkSubtle)
                                .padding(.horizontal, Spacing.space2)
                                .padding(.bottom, Spacing.space0_5)

                            ForEach(pages) { item in
                                SettingsNavRow(
                                    title: item.title,
                                    systemImage: item.image,
                                    selected: model.settingsPage == item,
                                    namespace: navNamespace
                                ) {
                                    PurlayFocus.clear()
                                    withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                                        model.selectSettingsPage(item)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, Spacing.space4)
        }
        .scrollIndicators(.automatic)
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(Brand.navSurface)
        .accessibilityLabel("Settings pages")
    }

    private func validateSelection() {
        model.selectSettingsPage(model.settingsPage)
    }

    @ViewBuilder private var page: some View {
        if model.availableSettingsPages.contains(model.settingsPage) {
            VStack(spacing: 0) {
                SettingsPageHeader(page: model.settingsPage)
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(height: Stroke.strokeHairline)
                Group {
                    switch model.settingsPage {
                    case .general: generalPage
                    case .appearance: appearancePage
                    case .notifications: notificationsPage
                    default: serverPage(model.settingsPage)
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ContentUnavailableView(
                "Settings Unavailable", systemImage: "lock", description: Text("Choose another settings page."))
        }
    }

    private var generalPage: some View {
        Form {
            Section("Startup") {
                Toggle(
                    "Open Purlay when I log in",
                    isOn: Binding(
                        get: { model.launchAtLogin == .on || model.launchAtLogin == .requiresApproval },
                        set: { model.setLaunchAtLogin($0) })
                )
                .disabled(model.launchAtLogin == .unavailable)
                if model.launchAtLogin == .requiresApproval {
                    Text("Approve Purlay in System Settings to finish enabling this.")
                        .font(.caption).foregroundStyle(Brand.inkMuted)
                    Button("Open System Settings") { model.openLoginItemSettings() }
                        .purlayActionButton(.secondary, compact: true, shape: .capsule)
                }
            }
            Section("Writing") {
                Toggle("Show keyboard hints below the composer", isOn: $hints)
                HStack(spacing: Spacing.space2) {
                    Text("Drafts are saved automatically. Use ↩ to send and ⇧↩ for a new line.")
                        .font(.caption)
                        .foregroundStyle(Brand.inkMuted)
                    Spacer(minLength: Spacing.space2)
                    KeycapPill("↩")
                    KeycapPill("⇧↩")
                }
            }
            Section("Support") {
                LabeledContent(
                    "Version",
                    value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                HStack {
                    Spacer()
                    Button(
                        copied ? "Diagnostics Copied" : "Copy Diagnostics",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    ) {
                        DiagnosticsPasteboard.copy(model)
                        copied = true
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .capsule)
                }
                Text("Includes versions and connection status. Messages and server addresses are excluded.")
                    .font(.caption).foregroundStyle(Brand.inkMuted)
            }
        }
    }

    private var appearancePage: some View {
        Form {
            Section("Window") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Translucent sidebar", isOn: $translucentSidebar)
                Toggle("Liquid Glass", isOn: $liquidGlass)
                Text(
                    "Controls, lists and buttons use the system's translucent glass. Off, they are solid. Reduce Transparency always wins."
                )
                .font(.callout).foregroundStyle(Brand.inkMuted)
            }
            Section("Messages") {
                Picker("Message spacing", selection: $compact) {
                    Text("Comfortable").tag(false)
                    Text("Compact").tag(true)
                }
                .pickerStyle(.segmented)
                Toggle("Always show timestamps", isOn: $timestamps)
            }
            Section {
                VStack(alignment: .leading, spacing: compact ? Spacing.space1 : Spacing.space3) {
                    HStack(alignment: .top, spacing: Spacing.space2_5) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Brand.accentText)
                            .frame(width: Size.sizeAvatarLg, height: Size.sizeAvatarLg)
                        VStack(alignment: .leading, spacing: Spacing.space0_5) {
                            HStack(spacing: Spacing.space1_5) {
                                Text("You").font(.callout.weight(.semibold)).foregroundStyle(Brand.ink)
                                Text("9:41 AM").font(.caption).foregroundStyle(Brand.inkSubtle)
                            }
                            Text("A little more room for good conversations.")
                                .font(.callout)
                                .foregroundStyle(Brand.ink)
                        }
                    }
                    HStack(spacing: Spacing.space2_5) {
                        Text(timestamps ? "9:42" : " ")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Brand.inkSubtle)
                            .frame(width: Size.sizeAvatarLg, alignment: .trailing)
                        Text("Make Purlay feel like home.")
                            .font(.callout)
                            .foregroundStyle(Brand.ink)
                    }
                }
                .padding(Spacing.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.surface100, in: .rect(cornerRadius: Radius.radiusMd))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                }
                .padding(.vertical, Spacing.space1)
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: compact)
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: timestamps)
            } header: {
                Text("Preview")
            }
        }
    }

    private var notificationsPage: some View {
        Form {
            NotificationPermissionSection()
            Section("On This Mac") {
                Toggle(
                    "Notify me while Purlay is in the background",
                    isOn: Binding(
                        get: { model.noticesOn }, set: { model.setNoticesOn($0) }))
                Text(
                    "Notifications show where you're needed, without revealing message contents. Your Dock badge stays up to date either way."
                )
                .font(.caption).foregroundStyle(Brand.inkMuted)
            }
            QuietHoursSection(model: model)
            Section {
                Label("Deep Work keeps interruptions quiet", systemImage: "moon")
                HStack(spacing: Spacing.space2) {
                    Text(
                        "Start Deep Work from the toolbar or press Shift-Command-D. Your messages will be waiting when you're ready."
                    )
                    .font(.callout).foregroundStyle(Brand.inkMuted)
                    KeycapPill("⇧⌘D")
                }
            } header: {
                Text(SharedWords.deepWork)
            }
            Section("Per Channel") {
                Text("Open Channel Details to choose all messages, mentions and replies, or mute a channel.")
                    .font(.callout).foregroundStyle(Brand.inkMuted)
            }
        }
    }

    private func serverPage(_ page: SettingsPage) -> some View {
        Form {
            if page == .profile { ProfileForm(model: model) }
            if page == .account, let me = model.me {
                Section("Signed In") {
                    LabeledContent("Email", value: me.user.email)
                    LabeledContent("Name", value: me.user.displayName)
                }
                DeviceSessionsSection(model: model).id(model.me?.user.id)
                if model.supportsBlocking { BlockedPeopleSection(model: model) }
            }
            // Who the workspace is, once, on its own page: the pages beside it in the sidebar are already its.
            if page == .workspace, let workspace = model.workspace {
                Section {
                    LabeledContent("Name", value: workspace.name)
                    LabeledContent("Address", value: workspace.slug)
                    LabeledContent("Your Role", value: model.workspaceRoleTitle)
                } header: {
                    Text(SharedWords.workspace)
                }
                WorkspaceTimeZoneSection(model: model)
            }
            if page == .members {
                SettingsMembersSection(model: model)
                    .id(model.workspace?.id)
                Section {
                    HStack {
                        Spacer()
                        Button("Invite People…", systemImage: "person.badge.plus") {
                            model.selectSettingsPage(.invitations)
                        }
                        .purlayActionButton(.secondary, compact: true, shape: .capsule)
                    }
                }
            }
            if page == .invitations {
                Section("How to Add Someone") {
                    Text("1. Open Invitations in your browser and create an invitation link.")
                    Text("2. Share the link with the person you want to invite.")
                    Text("3. They sign in and accept the invitation to join as a member.")
                    Text(
                        "Links last seven days and can be used by more than one person. Revoke a link when you no longer need it."
                    )
                    .font(.caption).foregroundStyle(Brand.inkMuted)
                }
            }
            Section {
                HStack {
                    Text("Opens in your browser. You may be asked to sign in there.")
                        .font(.caption).foregroundStyle(Brand.inkMuted)
                    Spacer(minLength: Spacing.space2)
                    Button {
                        guard model.availableSettingsPages.contains(page),
                            let destination = page.webPage, let url = model.webURL(destination)
                        else { return }
                        openURL(url)
                    } label: {
                        Label(page.action, systemImage: "arrow.up.right.square")
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .capsule)
                    .disabled(page.webPage.flatMap { model.webURL($0) } == nil)
                }
            }
        }
        .textSelection(.enabled)
    }
}

private struct SettingsPageHeader: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: Spacing.space3) {
            Image(systemName: page.image)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Brand.accentText)
                .frame(width: Size.sizeAvatarLg, height: Size.sizeAvatarLg)
                .background(Brand.accentSoft, in: .rect(cornerRadius: Radius.radiusMd))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Spacing.space0_5) {
                Text(page.title)
                    .purlayType(Typography.pageTitleNarrow)
                    .foregroundStyle(Brand.ink)
                if page.hasSubtitle {
                    Text(page.detail)
                        .font(.callout)
                        .foregroundStyle(Brand.inkMuted)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.space6)
        .padding(.vertical, Spacing.space4)
        .background(Brand.surface100)
    }
}

private struct SettingsNavRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let selected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Brand.accentText : (hovering ? Brand.ink : Brand.inkMuted))
                    .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected || hovering ? Brand.ink : Brand.inkMuted)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space2_5)
            .frame(maxWidth: .infinity, minHeight: Size.sizeSmall)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navSelected)
                        .matchedGeometryEffect(id: "settings.nav.active", in: namespace)
                } else if hovering {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navHover)
                }
            }
            .contentShape(.rect(cornerRadius: Radius.radiusMd))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension SettingsPage.Group {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .device: "On This Mac"
        case .account: "Your Account"
        case .workspace: "Workspace Administration"
        case .server: "Server Administration"
        }
    }
}

extension SettingsPage {
    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .notifications: "Notifications"
        case .profile: "Profile"
        case .account: "Account & Sessions"
        case .workspace: "Workspace Settings"
        case .members: "Members"
        case .invitations: "Invitations"
        case .integrations: "Integrations"
        case .audit: "Audit Log"
        case .data: "Data & History"
        case .server: "Server Settings"
        }
    }

    var image: String {
        switch self {
        case .general, .workspace: "gearshape"
        case .appearance: "circle.lefthalf.filled"
        case .notifications: "bell.badge"
        case .profile: "person.crop.circle"
        case .account: "key"
        case .members: "person.2"
        case .invitations: "person.badge.plus"
        case .integrations: "puzzlepiece.extension"
        case .audit: "list.clipboard"
        case .data: "externaldrive"
        case .server: "server.rack"
        }
    }

    fileprivate var hasSubtitle: Bool {
        switch self {
        case .general, .appearance, .notifications: false
        default: true
        }
    }

    fileprivate var detail: LocalizedStringKey {
        switch self {
        case .profile: "Your identity, title, status and time zone across this workspace."
        case .account: "Manage sign-in methods, passwords and active device sessions."
        case .workspace: "Manage the workspace name and shared configuration."
        case .members: "Manage workspace members and their roles."
        case .invitations: "Invite people and manage pending invitations."
        case .integrations: "Connect GitHub and manage workspace integrations."
        case .audit: "Review administrative changes and who made them."
        case .data: "Manage retention and workspace exports. Available to workspace owners."
        case .server: "Manage server configuration, sign-in methods and connected services."
        default: ""
        }
    }

    fileprivate var action: LocalizedStringKey {
        switch self {
        case .profile: "Open Profile in Browser"
        case .account: "Manage Account in Browser"
        case .members: "Manage Members in Browser"
        case .invitations: "Manage Invitations in Browser"
        case .integrations: "Manage Integrations in Browser"
        case .audit: "View Audit Log in Browser"
        case .data: "Manage Data in Browser"
        case .server: "Manage Server in Browser"
        default: "Open Settings in Browser"
        }
    }
}

private struct SettingsMembersSection: View {
    /// "@ada", and the title after it when the person has one.
    private func subtitle(of member: WorkspaceMember) -> String {
        let handle = "@" + member.user.username
        guard let title = member.profile.title, !title.isEmpty else { return handle }
        return handle + " · " + title
    }

    let model: AppModel
    @State private var members: WorkspaceMemberList = []
    @State private var loading = true
    @State private var failed = false
    @State private var request = 0

    var body: some View {
        Section("Members") {
            if loading {
                ProgressView("Loading members…")
            } else if failed {
                Text("Members couldn’t be loaded. Try again.").foregroundStyle(Brand.inkMuted)
                Button {
                    request += 1
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            } else if members.isEmpty {
                Text("No members to show.").foregroundStyle(Brand.inkMuted)
            } else {
                ForEach(members, id: \.user.id) { member in
                    HStack {
                        Avatar(user: member.user, size: 32)
                        VStack(alignment: .leading) {
                            HStack(spacing: Spacing.space1) {
                                Text(member.user.displayName).fontWeight(.medium)
                                if let emoji = member.profile.statusEmoji { Text(emoji) }
                            }
                            Text(subtitle(of: member)).font(.caption).foregroundStyle(Brand.inkMuted)
                        }
                        Spacer()
                        if member.accessKind == .guest {
                            Text("Guest").font(.caption).padding(.horizontal, Spacing.space2)
                                .background(Brand.surface200, in: .capsule)
                        }
                        Text(role(member.role)).foregroundStyle(Brand.inkMuted)
                    }
                }
            }
        }
        .task(id: request) {
            loading = true
            failed = false
            do {
                let result = try await model.readSettingsMembers()
                guard !Task.isCancelled else { return }
                members = result.sorted {
                    $0.user.displayName.localizedStandardCompare($1.user.displayName) == .orderedAscending
                }
                loading = false
            } catch {
                guard !Task.isCancelled else { return }
                members = []
                loading = false
                failed = true
            }
        }
    }

    private func role(_ role: UserRole) -> LocalizedStringKey {
        switch role {
        case .owner: "Owner"
        case .admin: "Administrator"
        case .member: "Member"
        case .unknown: "Other Role"
        }
    }
}
#endif
