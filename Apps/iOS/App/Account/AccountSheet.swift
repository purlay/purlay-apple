import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct AccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("app.appearance") private var appearance = "system"

    let sessions: WorkspaceSessions
    let onRequestSignOut: (SignOutScope) -> Void

    @State private var showingProfileEditor = false
    @State private var showingDevices = false
    @State private var showingEraseAccount = false
    @State private var confirmingSignOutChoice = false

    private var model: AppModel { sessions.active }

    var body: some View {
        NavigationStack {
            Form {
                if let me = model.me {
                    identitySection(me)
                }

                deepWorkSection

                if let workspace = model.workspace {
                    workspaceSection(workspace)
                }

                deviceSection
                securitySection
                aboutSection
                signOutSection
            }
            .navigationTitle(Text(Words.account))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(EngineWords.dismiss)) { dismiss() }
                }
            }
            .sheet(isPresented: $showingProfileEditor) {
                ProfileEditorSheet(model: model)
            }
            .sheet(isPresented: $showingDevices) {
                DevicesSheet(model: model)
            }
            .sheet(isPresented: $showingEraseAccount) {
                EraseAccountSheet(model: model)
            }
            .confirmationDialog(
                Text(Words.signOutOfPurlay),
                isPresented: $confirmingSignOutChoice,
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    dismiss()
                    onRequestSignOut(.thisDevice)
                } label: {
                    Text(Words.signOutThisDevice)
                }
                .accessibilityIdentifier("account.signOutThisDevice")

                Button(role: .destructive) {
                    dismiss()
                    onRequestSignOut(.everywhere)
                } label: {
                    Text(SharedWords.signOutEverywhereMenu)
                }
                .accessibilityIdentifier("account.signOutEverywhere")

                Button(role: .cancel) {
                } label: {
                    Text(SharedWords.cancel)
                }
            }
        }
        .presentationDetents([.large])
        // The sheet's links and switches in Purlay's blue, like the rest of the app, and not the system's.
        .tint(Brand.accent)
    }

    private func identitySection(_ me: MeResponse) -> some View {
        Section {
            HStack(spacing: Spacing.space3) {
                Circle()
                    .fill(Brand.avatar(for: me.user.id.value))
                    .frame(width: 52, height: 52)
                    .overlay {
                        // Two letters in a fixed circle: they scale with the text only as far as the circle holds them.
                        Text(verbatim: initials(for: me.user.displayName))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Brand.ink)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: me.user.displayName)
                        .font(.headline)
                        .foregroundStyle(Brand.ink)
                    Text(verbatim: "@\(me.user.username)")
                        .font(.subheadline)
                        .foregroundStyle(Brand.subtleInk(contrast))
                    if let title = me.profile.title, !title.isEmpty {
                        Text(verbatim: title)
                            .font(.caption)
                            .foregroundStyle(Brand.quietInk(contrast))
                    }
                }
            }
            .padding(.vertical, Spacing.space1)

            Button {
                showingProfileEditor = true
            } label: {
                Label {
                    Text(Words.yourProfile)
                } icon: {
                    Image(systemName: "person.text.rectangle")
                }
            }
        }
    }

    private var deepWorkSection: some View {
        Section {
            if model.deepWorkEnds != nil {
                HStack {
                    Label {
                        Text(Words.deepWorkMinutesActive(model.deepWorkMinutesLeft))
                            .foregroundStyle(Brand.warningText)
                    } icon: {
                        Image(systemName: "moon.fill")
                            .foregroundStyle(Brand.warningText)
                    }
                    Spacer()
                }
                Button(role: .destructive) {
                    Task { await model.endDeepWork() }
                } label: {
                    Text(Words.turnOffDeepWork)
                }
            } else {
                Menu {
                    Button {
                        Task { await model.startDeepWork(.halfHour) }
                    } label: {
                        Text(Words.focus30Min)
                    }
                    Button {
                        Task { await model.startDeepWork(.hour) }
                    } label: {
                        Text(Words.focus1Hour)
                    }
                    Button {
                        Task { await model.startDeepWork(.twoHours) }
                    } label: {
                        Text(Words.focus2Hours)
                    }
                    Button {
                        Task { await model.startDeepWork(.untilTomorrow) }
                    } label: {
                        Text(Words.focusUntilTomorrow)
                    }
                } label: {
                    // The name and its state side by side while they fit; at the largest sizes the state goes under the
                    // name, which was otherwise broken mid-word.
                    if dynamicTypeSize.isAccessibilitySize {
                        // The words alone: beside its symbol the name had too narrow a column and lost a letter.
                        VStack(alignment: .leading, spacing: Spacing.space1) {
                            Text(Words.deepWorkFocus)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(Words.focusOff)
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        HStack {
                            deepWorkLabel
                            Spacer()
                            Text(Words.focusOff)
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                    }
                }
            }
        }
    }

    private var deepWorkLabel: some View {
        Label {
            Text(Words.deepWorkFocus)
        } icon: {
            Image(systemName: "moon")
        }
    }

    private func workspaceSection(_ workspace: Workspace) -> some View {
        Section {
            // With more than one workspace the row below names this one and switches it; one row says it, not two.
            if sessions.choices.count <= 1 {
                LabeledContent {
                    Text(verbatim: workspace.name)
                } label: {
                    Text(SharedWords.workspace)
                }
            }

            if let role = model.workspaceRole {
                LabeledContent {
                    Text(roleLabel(role))
                } label: {
                    Text(Words.workspaceRole)
                }
            }

            if sessions.choices.count > 1 {
                Menu {
                    ForEach(sessions.choices, id: \.id) { candidate in
                        Button {
                            dismiss()
                            Task { await sessions.select(candidate.id) }
                        } label: {
                            if candidate.id == workspace.id {
                                Label {
                                    Text(verbatim: candidate.name)
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(verbatim: candidate.name)
                            }
                        }
                    }
                } label: {
                    HStack {
                        Label {
                            Text(SharedWords.workspace)
                        } icon: {
                            Image(systemName: "arrow.2.squarepath")
                        }
                        Spacer()
                        Text(verbatim: workspace.name)
                            .foregroundStyle(Brand.subtleInk(contrast))
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(Words.switchWorkspace(workspace.name)))
                }
            }

            if model.workspaceRole == .owner || model.workspaceRole == .admin,
                let url = model.webURL(.workspace)
            {
                Button {
                    openURL(url)
                } label: {
                    Label {
                        Text(Words.manageOnWeb)
                    } icon: {
                        Image(systemName: "safari")
                    }
                }
            }
        } header: {
            Text(Words.workspaceAndAdmin)
        }
    }

    private var deviceSection: some View {
        Section {
            Picker(selection: $appearance) {
                Text(Words.matchSystem).tag("system")
                Text(Words.lightAppearance).tag("light")
                Text(Words.darkAppearance).tag("dark")
            } label: {
                Label {
                    Text(Words.themeAppearance)
                } icon: {
                    Image(systemName: "circle.lefthalf.filled")
                }
            }
            .pickerStyle(.menu)

            #if os(iOS)
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                Button {
                    openURL(settingsURL)
                } label: {
                    HStack {
                        Label {
                            Text(Words.appLanguage)
                        } icon: {
                            Image(systemName: "globe")
                        }
                        Spacer()
                        leavesTheAppMark
                    }
                }

                if let notificationsURL = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button {
                        openURL(notificationsURL)
                    } label: {
                        HStack {
                            Label {
                                Text(Words.openDeviceSettings)
                            } icon: {
                                Image(systemName: "bell.badge")
                            }
                            Spacer()
                            leavesTheAppMark
                        }
                    }
                }
            }
            #endif
        } header: {
            Text(Words.devicePreferences)
        }
    }

    /// That a row opens Settings, outside the app. At the accessibility sizes the row's words need its width more, so the
    /// mark gives way (VoiceOver never read it).
    @ViewBuilder
    private var leavesTheAppMark: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            Image(systemName: "arrow.up.forward.app")
                .font(.caption)
                .foregroundStyle(Brand.subtleInk(contrast))
                .accessibilityHidden(true)
        }
    }

    private var securitySection: some View {
        Section {
            Button {
                showingDevices = true
            } label: {
                Label {
                    Text(Words.signedInDevices)
                } icon: {
                    Image(systemName: "laptopcomputer.and.iphone")
                }
            }

            if let url = model.webURL(.account) {
                Button {
                    openURL(url)
                } label: {
                    Label {
                        Text(Words.setUpTwoStepVerification)
                    } icon: {
                        Image(systemName: "lock.shield")
                    }
                }
            }

            Button(role: .destructive) {
                showingEraseAccount = true
            } label: {
                Label {
                    Text(Words.deleteAccountMenu)
                } icon: {
                    Image(systemName: "person.crop.circle.badge.minus")
                }
            }
        } header: {
            Text(Words.accountAndSecurity)
        }
    }

    private var aboutSection: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        return Section {
            if let host = model.server?.origin.host() {
                LabeledContent {
                    Text(verbatim: host)
                } label: {
                    Text(Words.connectedServer)
                }
            }
            LabeledContent {
                Text(verbatim: version)
            } label: {
                Text(Words.appVersion)
            }
            if let repoURL = URL(string: "https://github.com/purlay/purlay-apple") {
                Button {
                    openURL(repoURL)
                } label: {
                    Label {
                        Text(Words.viewSourceCode)
                    } icon: {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
            if let origin = model.webFrontDoor {
                Button {
                    openURL(origin.appending(path: "privacy"))
                } label: {
                    Label {
                        Text(Words.privacyPolicy)
                    } icon: {
                        Image(systemName: "hand.raised")
                    }
                }
                Button {
                    openURL(origin.appending(path: "terms"))
                } label: {
                    Label {
                        Text(Words.termsOfService)
                    } icon: {
                        Image(systemName: "doc.text")
                    }
                }
                Button {
                    openURL(origin)
                } label: {
                    Label {
                        Text(Words.getSupport)
                    } icon: {
                        Image(systemName: "lifepreserver")
                    }
                }
            }
        } header: {
            Text(Words.aboutThisApp)
        }
    }

    private var signOutSection: some View {
        Section {
            Button(role: .destructive) {
                confirmingSignOutChoice = true
            } label: {
                Text(Words.signOutOfPurlay)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .disabled(sessions.isChangingSession)
        }
    }

    private func roleLabel(_ role: UserRole) -> LocalizedStringResource {
        switch role {
        case .owner: Words.workspaceOwner
        case .admin: Words.workspaceAdmin
        case .member, .unknown: Words.workspaceMember
        }
    }

    private func initials(for name: String) -> String {
        let parts = name.split(whereSeparator: { $0.isWhitespace })
        if parts.count >= 2, let first = parts.first?.first, let last = parts.last?.first {
            return String([first, last]).uppercased()
        }
        return name.first.map { String($0).uppercased() } ?? "?"
    }
}

private struct ProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AppModel

    @State private var displayName = ""
    @State private var title = ""
    @State private var status = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.nameFollowsGitHub {
                        LabeledContent {
                            Text(verbatim: displayName)
                        } label: {
                            Text(Words.displayName)
                        }
                        Text(Words.manageByGitHubNote)
                            .font(.footnote)
                            .foregroundStyle(Brand.inkMuted)
                    } else {
                        TextField(text: $displayName) { Text(Words.displayName) }
                    }
                    TextField(text: $title) { Text(Words.jobTitle) }
                    TextField(text: $status) { Text(Words.statusMessage) }
                }
            }
            .navigationTitle(Text(Words.yourProfile))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        Text(saving ? Words.savingChanges : Words.saveProfile)
                    }
                    .disabled(saving || currentEdit.problem != nil)
                }
            }
            .onAppear {
                if let me = model.me {
                    let edit = ProfileEdit(me)
                    displayName = edit.displayName
                    title = edit.title
                    status = edit.status
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var currentEdit: ProfileEdit {
        let existing = model.me.map(ProfileEdit.init)
        return ProfileEdit(
            displayName: displayName,
            title: title,
            status: status,
            statusEmoji: existing?.statusEmoji ?? "",
            statusUntil: existing?.statusUntil,
            timeZone: existing?.timeZone ?? TimeZone.current.identifier)
    }

    private func save() async {
        saving = true
        defer { saving = false }
        if await model.saveProfile(currentEdit) {
            dismiss()
        }
    }
}

private struct DevicesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AppModel

    @State private var sessions: [DeviceSession] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView()
                } else if failed {
                    ContentUnavailableView {
                        Label {
                            Text(Words.devicesLoadFailed)
                        } icon: {
                            Image(systemName: "laptopcomputer.and.iphone")
                        }
                    } actions: {
                        Button {
                            Task { await load() }
                        } label: {
                            Text(EngineWords.tryAgain)
                        }
                        .purlayButton(.primary)
                    }
                } else if sessions.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(Words.noActiveDevices)
                        } icon: {
                            Image(systemName: "laptopcomputer.and.iphone")
                        }
                    }
                } else {
                    List {
                        ForEach(sessions, id: \.id) { session in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: session.name ?? session.kind.rawValue)
                                        .font(.headline)
                                    Text(session.lastUsedAt.date, format: .dateTime.day().month().hour().minute())
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(Brand.inkMuted)
                                }
                                Spacer()
                                if session.current {
                                    Text(Words.thisDevice)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Brand.successText)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Brand.successSubtle, in: Capsule())
                                } else {
                                    Button(role: .destructive) {
                                        Task {
                                            try? await model.endDeviceSession(session.id)
                                            await load()
                                        }
                                    } label: {
                                        Text(Words.signOutDevice)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            .frame(minHeight: Size.sizeTouch)
                        }
                    }
                }
            }
            .navigationTitle(Text(Words.signedInDevices))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(EngineWords.dismiss)) { dismiss() }
                }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        loading = true
        failed = false
        defer { loading = false }
        do {
            sessions = try await model.deviceSessions()
        } catch {
            failed = true
        }
    }
}

private struct EraseAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AppModel

    @State private var confirmation = ""
    @State private var busy = false
    @State private var errorWords: LocalizedStringResource?

    var body: some View {
        NavigationStack {
            Form {
                if let username = model.me?.user.username {
                    Section {
                        Text(verbatim: username)
                            .font(.headline.monospaced())
                        TextField(text: $confirmation) {
                            Text(Words.typeUsernameToConfirm)
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    }
                }

                if let errorWords {
                    Section {
                        Text(errorWords)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                }

                Section {
                    if model.erasureNeedsReauthentication {
                        Button {
                            Task { await reauthenticate() }
                        } label: {
                            Text(Words.reauthenticateToErase)
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(busy)
                    } else {
                        Button(role: .destructive) {
                            Task { await erase() }
                        } label: {
                            Text(Words.eraseAccountButton)
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(busy || confirmation.isEmpty)
                    }
                }
            }
            .navigationTitle(Text(Words.deleteYourAccount))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func reauthenticate() async {
        busy = true
        defer { busy = false }
        let result = await model.reauthenticate()
        errorWords = EngineWords.reauthentication(result)
    }

    private func erase() async {
        busy = true
        defer { busy = false }
        let result = await model.eraseAccount(confirmation: confirmation)
        if let message = EngineWords.erasure(result) {
            errorWords = message
        } else {
            dismiss()
        }
    }
}
