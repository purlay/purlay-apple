import FeatureChat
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
    /// Signs out once the person has confirmed here, so that a Cancel on the way leaves them where they were.
    let onSignOut: (SignOutScope) -> Void

    @State private var showingProfileEditor = false
    @State private var showingDevices = false
    @State private var showingBlockedPeople = false
    @State private var showingEraseAccount = false
    @State private var showingTimeZonePicker = false
    @State private var confirmingSignOutChoice = false
    @State private var confirmingEverywhere = false
    /// A sign-out asked for while messages are unsent: it waits for the person to accept that they are deleted.
    @State private var signOutLosingUnsent: SignOutScope?
    @State private var quietStartDate = QuietHoursClock.date(minutes: 22 * 60)
    @State private var quietEndDate = QuietHoursClock.date(minutes: 8 * 60)

    @State private var serverLinks: ServerLinks?

    private var model: AppModel { sessions.active }

    var body: some View {
        NavigationStack {
            Form {
                if let me = model.me {
                    identitySection(me)
                        .listRowBackground(Brand.surface100)
                }

                deepWorkSection
                    .listRowBackground(Brand.surface100)
                quietHoursSection
                    .listRowBackground(Brand.surface100)

                if let workspace = model.workspace {
                    workspaceSection(workspace)
                        .listRowBackground(Brand.surface100)
                }

                deviceSection
                    .listRowBackground(Brand.surface100)
                securitySection
                    .listRowBackground(Brand.surface100)
                aboutSection
                    .listRowBackground(Brand.surface100)
                signOutSection
                    .listRowBackground(Brand.surface100)
            }
            // The sheet's links and switches in Purlay's blue, like the rest of the app, and not the system's. Only the form's:
            // the close button in the bar keeps the ink every other sheet's has.
            .tint(Brand.accent)
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.account))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                }
            }
            .sheet(isPresented: $showingProfileEditor) {
                ProfileEditorSheet(model: model)
            }
            .sheet(isPresented: $showingDevices) {
                DevicesSheet(model: model)
            }
            .sheet(isPresented: $showingBlockedPeople) {
                BlockedPeopleSheet(model: model)
            }
            .sheet(isPresented: $showingEraseAccount) {
                EraseAccountSheet(model: model)
            }
            .sheet(isPresented: $showingTimeZonePicker) {
                TimeZonePickerSheet(currentZone: model.workspaceTimeZone) { chosen in
                    await model.setWorkspaceTimeZone(chosen)
                }
            }
            .task {
                await model.loadQuietHours()
                syncQuietDates()
            }
            .task { serverLinks = await model.serverLinks() }
            // An alert and not a popover, so Cancel is always there to see.
            .alert(Text(Words.signOutOfPurlay), isPresented: $confirmingSignOutChoice) {
                Button(role: .destructive) {
                    requestSignOut(.thisDevice)
                } label: {
                    Text(Words.signOutThisDevice)
                }
                .accessibilityIdentifier("account.signOutThisDevice")

                Button(role: .destructive) {
                    requestSignOut(.everywhere)
                } label: {
                    Text(SharedWords.signOutEverywhereMenu)
                }
                .accessibilityIdentifier("account.signOutEverywhere")

                Button(role: .cancel) {
                } label: {
                    Text(SharedWords.cancel)
                }
            }
            .alert(Text(SharedWords.signOutEverywhere), isPresented: $confirmingEverywhere) {
                Button(role: .destructive) {
                    signOut(.everywhere)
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
            .alert(
                Text(Words.unsentWillBeDeleted(model.unsentMessageCount)),
                isPresented: Binding(
                    get: { signOutLosingUnsent != nil },
                    set: { if !$0 { signOutLosingUnsent = nil } }),
                presenting: signOutLosingUnsent
            ) { scope in
                Button(role: .destructive) {
                    signOut(scope)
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
        }
        .presentationDetents([.large])
        .presentationBackground(Brand.surface000)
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

    /// Quiet hours live on the server (D-234): they hold back push and mail on the profile's clock, as Deep Work does.
    private var quietHoursEnabled: Binding<Bool> {
        Binding {
            model.quietHours != nil
        } set: { on in
            Task {
                if on {
                    await model.setQuietHours(
                        from: QuietHoursClock.minutes(of: quietStartDate), to: QuietHoursClock.minutes(of: quietEndDate)
                    )
                } else {
                    await model.setQuietHours(from: nil, to: nil)
                }
                syncQuietDates()
            }
        }
    }

    private var quietHoursSection: some View {
        Section {
            Toggle(isOn: quietHoursEnabled) {
                Label {
                    Text(Words.quietHoursToggle)
                } icon: {
                    Image(systemName: "moon.zzz")
                }
            }
            .disabled(!model.quietHoursLoaded)
            if model.quietHours != nil {
                DatePicker(selection: $quietStartDate, displayedComponents: .hourAndMinute) {
                    Text(Words.quietHoursStart)
                }
                DatePicker(selection: $quietEndDate, displayedComponents: .hourAndMinute) {
                    Text(Words.quietHoursEnd)
                }
                .onChange(of: quietStartDate) { _, _ in saveQuietTimes() }
                .onChange(of: quietEndDate) { _, _ in saveQuietTimes() }
            }
        } header: {
            Text(Words.quietHoursSection)
        } footer: {
            Text(Words.quietHoursHint)
        }
    }

    private func syncQuietDates() {
        if let hours = model.quietHours {
            quietStartDate = QuietHoursClock.date(minutes: hours.from)
            quietEndDate = QuietHoursClock.date(minutes: hours.to)
        }
    }

    /// A change to either time is saved once it differs from what the server holds; equal ends are refused in words.
    private func saveQuietTimes() {
        guard let hours = model.quietHours else { return }
        let from = QuietHoursClock.minutes(of: quietStartDate)
        let to = QuietHoursClock.minutes(of: quietEndDate)
        guard from != hours.from || to != hours.to else { return }
        Task {
            if await !model.setQuietHours(from: from, to: to, days: hours.days) { syncQuietDates() }
        }
    }

    /// The workspace this sheet is in, said once: the section is named for it, so no row says "Workspace" again.
    private func workspaceSection(_ workspace: Workspace) -> some View {
        Section {
            // With more than one workspace the row that names this one also switches it; with one it only names it.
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
                    HStack(spacing: Spacing.space2) {
                        Label {
                            workspaceIdentity(workspace)
                        } icon: {
                            Image(systemName: "arrow.2.squarepath")
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Brand.subtleInk(contrast))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(Words.switchWorkspace(workspace.name)))
                    .accessibilityValue(model.workspaceRole.map { Text(roleSentence($0)) } ?? Text(verbatim: ""))
                }
            } else {
                workspaceIdentity(workspace)
                    .accessibilityElement(children: .combine)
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

            Button {
                showingTimeZonePicker = true
            } label: {
                timeZoneRow(model.workspaceTimeZone)
            }
            .accessibilityValue(Text(verbatim: TimeZoneName.full(model.workspaceTimeZone)))
        } header: {
            Text(SharedWords.workspace)
        }
    }

    /// The zone's city and name when the row has room for both beside its label, else its city: the label stays on one line.
    /// At the largest text sizes the zone goes under the label.
    private func timeZoneRow(_ identifier: String) -> some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space1))
            : AnyLayout(HStackLayout(spacing: Spacing.space2))
        return layout {
            Label {
                Text(Words.workspaceTimeZone)
            } icon: {
                Image(systemName: "clock.badge.checkmark")
            }
            .layoutPriority(1)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            ViewThatFits(in: .horizontal) {
                Text(verbatim: TimeZoneName.full(identifier))
                Text(verbatim: TimeZoneName.city(identifier))
            }
            .lineLimit(1)
            .foregroundStyle(Brand.subtleInk(contrast))
            .accessibilityHidden(true)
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

            if model.supportsBlocking {
                Button {
                    showingBlockedPeople = true
                } label: {
                    Label {
                        Text(SharedWords.blockedPeople)
                    } icon: {
                        Image(systemName: "hand.raised")
                    }
                }
                .accessibilityIdentifier("account.blockedPeople")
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
                        .foregroundStyle(Brand.dangerText)
                }
            }
        } header: {
            Text(Words.accountAndSecurity)
        }
    }

    /// A row that opens an address the server publishes; no row while it publishes none.
    @ViewBuilder
    private func linkRow(_ url: URL?, _ title: LocalizedStringResource, systemImage: String) -> some View {
        if let url {
            Button {
                openURL(url)
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: systemImage)
                }
            }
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
            linkRow(serverLinks?.privacy, Words.privacyPolicy, systemImage: "hand.raised")
            linkRow(serverLinks?.terms, Words.termsOfService, systemImage: "doc.text")
            linkRow(serverLinks?.support, Words.getSupport, systemImage: "lifepreserver")
        } header: {
            Text(Words.aboutThisApp)
        }
    }

    /// A sign-out with nothing unsent on this device goes at once (everywhere asks first); one with unsent messages asks before
    /// deleting them. Each question is asked over this sheet, which closes only when the person goes ahead.
    private func requestSignOut(_ scope: SignOutScope) {
        if WorkspaceShell.asksBeforeSigningOut(unsent: model.unsentMessageCount) {
            signOutLosingUnsent = scope
        } else if scope == .everywhere {
            confirmingEverywhere = true
        } else {
            signOut(.thisDevice)
        }
    }

    private func signOut(_ scope: SignOutScope) {
        dismiss()
        onSignOut(scope)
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

    /// The workspace's name and, under it, what the person is in it.
    private func workspaceIdentity(_ workspace: Workspace) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space0_5) {
            Text(verbatim: workspace.name)
                .foregroundStyle(Brand.ink)
            if let role = model.workspaceRole {
                Text(roleSentence(role))
                    .font(.subheadline)
                    .foregroundStyle(Brand.subtleInk(contrast))
            }
        }
        .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
    }

    private func roleSentence(_ role: UserRole) -> LocalizedStringResource {
        switch role {
        case .owner: Words.youAreOwner
        case .admin: Words.youAreAdmin
        case .member, .unknown: Words.youAreMember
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let model: AppModel

    @State private var displayName = ""
    @State private var title = ""
    @State private var status = ""
    @State private var saving = false

    /// A field that keeps its name once it is filled in; the placeholder alone left three unnamed lines.
    private func field(_ name: LocalizedStringResource, text: Binding<String>) -> some View {
        LabeledContent {
            TextField(text: text) { Text(name) }
                .labelsHidden()
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        } label: {
            Text(name)
        }
    }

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
                        field(Words.displayName, text: $displayName)
                    }
                    field(Words.jobTitle, text: $title)
                    field(Words.statusMessage, text: $status)
                }
                .listRowBackground(Brand.surface100)
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.yourProfile))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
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
        .presentationBackground(Brand.surface000)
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
    @State private var errorMessage: String?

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
                    } description: {
                        if let errorMessage {
                            Text(verbatim: errorMessage)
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
                        if let errorMessage {
                            Section {
                                Text(verbatim: errorMessage)
                                    .font(.footnote)
                                    .foregroundStyle(Brand.dangerText)
                            }
                            .listRowBackground(Brand.surface100)
                        }

                        ForEach(sessions, id: \.id) { session in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: session.name ?? session.kind.rawValue)
                                        .font(.headline)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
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
                                            errorMessage = nil
                                            do {
                                                try await model.endDeviceSession(session.id)
                                                await load()
                                            } catch {
                                                errorMessage = error.localizedDescription
                                            }
                                        }
                                    } label: {
                                        Text(Words.signOutDevice)
                                    }
                                    .buttonStyle(.bordered)
                                    .frame(minHeight: Size.sizeTouch)
                                    .hoverEffect(.highlight)
                                }
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .listRowBackground(Brand.surface100)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.signedInDevices))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func load() async {
        loading = true
        failed = false
        errorMessage = nil
        defer { loading = false }
        do {
            sessions = try await model.deviceSessions()
        } catch {
            failed = true
            errorMessage = error.localizedDescription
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
                    } footer: {
                        Text(Words.eraseConsequences)
                    }
                    .listRowBackground(Brand.surface100)
                }

                if let errorWords {
                    Section {
                        Text(errorWords)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                    .listRowBackground(Brand.surface100)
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
                .listRowBackground(Brand.surface100)
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.deleteYourAccount))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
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

private struct TimeZonePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let currentZone: String
    let onSelect: (String) async -> Bool

    @State private var query = ""
    @State private var saving = false

    private var matchingZones: [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = TimeZone.knownTimeZoneIdentifiers
        guard !trimmed.isEmpty else { return all }
        return all.filter { TimeZoneName.matches($0, query: trimmed) }
    }

    var body: some View {
        NavigationStack {
            List(matchingZones, id: \.self) { identifier in
                Button {
                    Task {
                        saving = true
                        defer { saving = false }
                        if await onSelect(identifier) {
                            dismiss()
                        }
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: Spacing.space0_5) {
                            Text(verbatim: TimeZoneName.city(identifier))
                                .foregroundStyle(Brand.ink)
                            if let name = TimeZoneName.name(identifier) {
                                Text(verbatim: name)
                                    .font(.caption)
                                    .foregroundStyle(Brand.subtleInk(contrast))
                            }
                        }
                        Spacer()
                        if identifier == currentZone {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Brand.accentText)
                        }
                    }
                    .frame(minHeight: Size.sizeTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .disabled(saving)
                .listRowBackground(Brand.surface100)
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.selectTimeZone))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(text: $query, prompt: Text(Words.searchTimeZones))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                        .disabled(saving)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }
}
