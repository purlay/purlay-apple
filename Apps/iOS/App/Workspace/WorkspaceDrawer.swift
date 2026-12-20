import FeatureChat
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

enum WorkspaceUtilityPage: Hashable, Identifiable {
    case topics
    case reminders
    case scheduled
    case drafts

    var id: Self { self }
}

/// The slide-over that switches workspaces, with the quick focus actions, Projects, Workspace Tools, Channels and the person's own card.
///
/// It stays in the hierarchy while closed, off the leading edge, so opening and closing are one interruptible movement of
/// the same view and a drag moves it under the finger.
struct WorkspaceDrawer: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL

    let sessions: WorkspaceSessions
    let activeWorkspace: Workspace
    let isOpen: Bool
    let onDismiss: () -> Void
    let onCreateWorkspace: () -> Void
    let onOpenAccount: () -> Void
    /// The Projects section on screen, marked in the list; nil while another tab is in front.
    var openProjectSection: ProjectSection?
    var onSelectProjectSection: (ProjectSection) -> Void = { _ in }
    var onCreateProject: () -> Void = {}
    var onOpenUtility: (WorkspaceUtilityPage) -> Void = { _ in }
    var onOpenChannel: (Uuid) -> Void = { _ in }

    /// How far the panel has been dragged towards closing; it is zero again when the finger lifts.
    @GestureState private var dragOffset: CGFloat = 0

    /// Past either, a drag that ends closes the drawer.
    private static let closingTravel: CGFloat = 64
    private static let closingThrow: CGFloat = 140

    /// The panel's width: most of a phone's, never past what reads well; all but a margin at the accessibility text sizes,
    /// where a name needs every point.
    static func panelWidth(in available: CGFloat, accessibilitySize: Bool) -> CGFloat {
        if accessibilitySize { return max(0, available - 24) }
        return min(324, max(280, available * 0.82))
    }

    var body: some View {
        GeometryReader { proxy in
            let leadingInset = proxy.safeAreaInsets.leading
            let width = Self.panelWidth(
                in: max(0, proxy.size.width - leadingInset),
                accessibilitySize: dynamicTypeSize.isAccessibilitySize
            )
            let travelled = max(0, 1 + dragOffset / max(width + leadingInset, 1))
            ZStack(alignment: .leading) {
                Brand.scrim
                    .opacity(isOpen ? travelled : 0)
                    .ignoresSafeArea()
                    .onTapGesture { onDismiss() }
                    .accessibilityHidden(true)

                drawerBody(leadingInset: leadingInset)
                    .frame(width: width + leadingInset)
                    .frame(maxHeight: .infinity)
                    .background(Brand.navSurface)
                    .overlay(alignment: .trailing) {
                        Rectangle()
                            .fill(contrast == .increased ? Brand.borderStrong : Brand.navBorder)
                            .frame(width: Stroke.strokeHairline)
                            .ignoresSafeArea()
                    }
                    // The panel is what VoiceOver stays in while it is open: a container, so everything in it is reached.
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(isOpen ? .isModal : [])
                    .accessibilityAction(.escape) { onDismiss() }
                    // One shadow for the panel, not one for each card inside it.
                    .compositingGroup()
                    .shadow(color: Brand.scrim.opacity(isOpen ? 0.55 : 0), radius: 24, x: 8, y: 0)
                    // Closed, it rests past the edge with its shadow.
                    .offset(x: isOpen ? dragOffset : -(width + leadingInset + 48))
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .updating($dragOffset) { value, offset, _ in
                                offset = min(0, value.translation.width)
                            }
                            .onEnded { value in
                                if value.translation.width < -Self.closingTravel
                                    || value.predictedEndTranslation.width < -Self.closingThrow
                                {
                                    onDismiss()
                                }
                            }
                    )
            }
        }
        .ignoresSafeArea(edges: .leading)
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
        .purlayAnimation(.smooth, value: isOpen)
        // Under the finger nothing is animated; when it lifts, the panel settles.
        .purlayAnimation(.smooth, value: dragOffset == 0)
        .sensoryFeedback(.selection, trigger: isOpen)
    }

    private func drawerBody(leadingInset: CGFloat) -> some View {
        let model = sessions.active
        let choices = sessions.choices
        let memberships = model.me?.memberships ?? []
        let roles = Dictionary(memberships.map { ($0.workspace.id, $0.role) }, uniquingKeysWith: { first, _ in first })
        let myRole = roles[activeWorkspace.id]

        return VStack(spacing: 0) {
            headerBand

            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.space5) {
                    workspacesSection(choices: choices, roles: roles)
                    if model.projectsAvailable {
                        projectsSection(model: model)
                    }
                    workspaceToolsSection(model: model)
                    quickChannelsSection(model: model)
                    quickActionsSection(model: model, myRole: myRole)
                }
                .padding(.horizontal, Spacing.space4)
                .padding(.vertical, Spacing.space4)
            }

            Divider()
                .overlay(contrast == .increased ? Brand.borderStrong : Brand.navBorder)
            accountFooter(model: model)
        }
        .padding(.leading, leadingInset)
    }

    private var headerBand: some View {
        HStack(spacing: Spacing.space3) {
            PurlayMark()
                .frame(width: 28, height: 28)

            // At the accessibility sizes the title takes the lines it needs instead of being cut.
            Text(SharedWords.workspaces)
                .font(.title3.weight(.bold))
                .foregroundStyle(Brand.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.6)

            Spacer(minLength: 0)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.quietInk(contrast))
                    .frame(width: Size.sizeTouch, height: Size.sizeTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(Text(SharedWords.close))
            .accessibilityIdentifier("workspace.drawer.close")
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space1)
    }

    private func workspacesSection(choices: [Workspace], roles: [Uuid: UserRole]) -> some View {
        let items = choices.isEmpty ? [activeWorkspace] : choices
        return VStack(alignment: .leading, spacing: Spacing.space2) {
            ForEach(items, id: \.id) { candidate in
                let isSelected = candidate.id == activeWorkspace.id
                let role = roles[candidate.id]
                Button {
                    onDismiss()
                    if !isSelected {
                        Task { await sessions.select(candidate.id) }
                    }
                } label: {
                    HStack(spacing: Spacing.space3) {
                        WorkspaceMonogram(workspace: candidate, selected: isSelected, side: 40)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: candidate.name)
                                .font(.body.weight(isSelected ? .bold : .semibold))
                                .foregroundStyle(Brand.ink)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)

                            // An address is read whole: wrapped at the accessibility sizes, cut in its middle otherwise.
                            Text(verbatim: candidate.slug)
                                .font(.caption)
                                .foregroundStyle(Brand.subtleInk(contrast))
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                                .truncationMode(.middle)

                            if let role {
                                Text(roleLabel(role))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(isSelected ? Brand.accentText : Brand.quietInk(contrast))
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        isSelected ? Brand.surface100 : Brand.surface200,
                                        in: Capsule())
                            }
                        }

                        Spacer(minLength: 0)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.body)
                                .foregroundStyle(Brand.accentText)
                        }
                    }
                    .padding(Spacing.space3)
                    .background(
                        isSelected ? Brand.navSelected : Brand.surface100,
                        in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                            .strokeBorder(
                                isSelected
                                    ? Brand.accent.opacity(0.45)
                                    : (contrast == .increased ? Brand.borderStrong : Brand.navBorder),
                                lineWidth: Stroke.strokeHairline)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(Text(verbatim: choiceLabel(candidate, in: choices)))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Button {
                onDismiss()
                onCreateWorkspace()
            } label: {
                HStack(spacing: Spacing.space3) {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.accentSubtle)
                        .frame(width: 40, height: 40)
                        .overlay {
                            Image(systemName: "plus")
                                .font(.body.weight(.bold))
                                .foregroundStyle(Brand.accentText)
                        }
                    Text(Words.newWorkspace)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Brand.accentText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Spacing.space3)
                .padding(.vertical, Spacing.space2)
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
        }
    }

    private func projectsSection(model: AppModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            Text(ProjectsWords.projects)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .textCase(.uppercase)
                .padding(.leading, Spacing.space1)

            VStack(spacing: 0) {
                drawerRowButton(
                    title: Text(ProjectsWords.overview),
                    isSelected: openProjectSection == .overview,
                    symbol: "square.grid.2x2"
                ) {
                    onDismiss()
                    onSelectProjectSection(.overview)
                }

                rowDivider
                drawerRowButton(
                    title: Text(ProjectsWords.myWork),
                    isSelected: openProjectSection == .myWork,
                    symbol: "checklist"
                ) {
                    onDismiss()
                    onSelectProjectSection(.myWork)
                }

                rowDivider
                drawerRowButton(
                    title: Text(ProjectsWords.noProject),
                    isSelected: openProjectSection == .noProject,
                    symbol: "tray"
                ) {
                    onDismiss()
                    onSelectProjectSection(.noProject)
                }

                ForEach(model.activeProjects.prefix(6), id: \.id) { project in
                    rowDivider
                    drawerRowButton(
                        title: Text(verbatim: project.name),
                        isSelected: openProjectSection == .project(project.id),
                        symbol: "folder",
                        trailingText: project.key
                    ) {
                        onDismiss()
                        onSelectProjectSection(.project(project.id))
                    }
                }

                rowDivider
                drawerRowButton(
                    title: Text(ProjectsWords.newProject),
                    symbol: "plus.circle",
                    accent: true
                ) {
                    onDismiss()
                    onCreateProject()
                }
            }
            .background(Brand.surface100, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                    .strokeBorder(
                        contrast == .increased ? Brand.borderStrong : Brand.navBorder, lineWidth: Stroke.strokeHairline)
            }
        }
    }

    private func workspaceToolsSection(model: AppModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            Text(Words.workspaceTools)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .textCase(.uppercase)
                .padding(.leading, Spacing.space1)

            VStack(spacing: 0) {
                drawerRowButton(title: Text(Words.openQuestions), symbol: "text.bubble") {
                    onDismiss()
                    onOpenUtility(.topics)
                }

                if model.supportsReminders {
                    rowDivider
                    drawerRowButton(
                        title: Text(Words.reminders),
                        symbol: "bell.badge",
                        badgeCount: model.reminderItems.count
                    ) {
                        onDismiss()
                        onOpenUtility(.reminders)
                    }
                }

                if model.supportsScheduling {
                    rowDivider
                    drawerRowButton(
                        title: Text(Words.scheduledMessages),
                        symbol: "clock",
                        badgeCount: model.scheduledItems.count
                    ) {
                        onDismiss()
                        onOpenUtility(.scheduled)
                    }
                }

                rowDivider
                drawerRowButton(
                    title: Text(Words.drafts),
                    symbol: "square.and.pencil",
                    badgeCount: model.draftCount
                ) {
                    onDismiss()
                    onOpenUtility(.drafts)
                }
            }
            .background(Brand.surface100, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                    .strokeBorder(
                        contrast == .increased ? Brand.borderStrong : Brand.navBorder, lineWidth: Stroke.strokeHairline)
            }
        }
    }

    @ViewBuilder
    private func quickChannelsSection(model: AppModel) -> some View {
        let joined = model.sidebar.flatMap(\.channels).filter { $0.state != nil }
        let publicChannels = joined.filter { $0.type != .directMessage }.prefix(6)
        let dms = joined.filter { $0.type == .directMessage }.prefix(5)
        if !publicChannels.isEmpty || !dms.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                Text(Words.quickChannels)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.subtleInk(contrast))
                    .textCase(.uppercase)
                    .padding(.leading, Spacing.space1)

                VStack(spacing: 0) {
                    let combined = Array(publicChannels) + Array(dms)
                    ForEach(Array(combined.enumerated()), id: \.element.id) { index, channel in
                        if index > 0 {
                            rowDivider
                        }
                        drawerRowButton(
                            title: Text(verbatim: channel.title),
                            symbol: channel.type == .directMessage
                                ? "person"
                                : (channel.type == .private ? "lock" : "number"),
                            badgeCount: channel.state?.unreadCount ?? 0
                        ) {
                            onDismiss()
                            onOpenChannel(channel.id)
                        }
                    }
                }
                .background(Brand.surface100, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                        .strokeBorder(
                            contrast == .increased ? Brand.borderStrong : Brand.navBorder,
                            lineWidth: Stroke.strokeHairline)
                }
            }
        }
    }

    private var rowDivider: some View {
        Divider()
            .overlay(contrast == .increased ? Brand.borderStrong : Brand.navBorder)
            .padding(.leading, 48)
    }

    private func drawerRowButton(
        title: Text,
        isSelected: Bool = false,
        symbol: String,
        trailingText: String? = nil,
        badgeCount: Int = 0,
        accent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.space3) {
                Image(systemName: symbol)
                    .font(.body)
                    // The open place reads by more than its tint: its symbol fills and its name goes bold.
                    .symbolVariant(isSelected ? .fill : .none)
                    .foregroundStyle(accent || isSelected ? Brand.accentText : Brand.quietInk(contrast))
                    .frame(width: 24)
                title
                    .font(.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(accent ? Brand.accentText : Brand.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                Spacer(minLength: 0)
                if let trailingText {
                    Text(verbatim: trailingText)
                        .font(.caption2.weight(.semibold).monospaced())
                        .foregroundStyle(Brand.subtleInk(contrast))
                }
                if badgeCount > 0 {
                    PurlayBadge(Text(badgeCount, format: .number), prominent: false)
                }
            }
            .padding(Spacing.space3)
            .frame(minHeight: Size.sizeTouch)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.radiusControl, style: .continuous)
                        .fill(Brand.navSelected)
                        .padding(Spacing.space1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func quickActionsSection(model: AppModel, myRole: UserRole?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            Text(Words.quickActions)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .textCase(.uppercase)
                .padding(.leading, Spacing.space1)

            VStack(spacing: 0) {
                if model.deepWorkEnds != nil {
                    HStack(spacing: Spacing.space3) {
                        Image(systemName: "moon.fill")
                            .font(.body)
                            .foregroundStyle(Brand.warningText)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SharedWords.deepWork)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Brand.ink)
                            Text(Words.deepWorkMinutesActive(model.deepWorkMinutesLeft))
                                .font(.caption)
                                .foregroundStyle(Brand.warningText)
                        }
                        Spacer(minLength: 0)
                        Button {
                            Task { await model.endDeepWork() }
                        } label: {
                            Text(Words.turnOff)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Brand.warningText)
                                .padding(.horizontal, Spacing.space2_5)
                                .padding(.vertical, Spacing.space1_5)
                                .background(Brand.warningSubtle, in: Capsule())
                                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                    }
                    .padding(.leading, Spacing.space3)
                    .padding(.trailing, Spacing.space1)
                    .padding(.vertical, Spacing.space1)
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
                    } label: {
                        HStack(spacing: Spacing.space3) {
                            Image(systemName: "moon.fill")
                                .font(.body)
                                .foregroundStyle(Brand.quietInk(contrast))
                                .frame(width: 24)
                            Text(SharedWords.deepWork)
                                .font(.body)
                                .foregroundStyle(Brand.ink)
                            Spacer(minLength: 0)
                            Text(Words.focusOff)
                                .font(.caption)
                                .foregroundStyle(Brand.subtleInk(contrast))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        .padding(Spacing.space3)
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                }

                if myRole == .owner || myRole == .admin, let adminURL = model.webURL(.workspace) {
                    rowDivider
                    Button {
                        onDismiss()
                        openURL(adminURL)
                    } label: {
                        HStack(spacing: Spacing.space3) {
                            Image(systemName: "safari")
                                .font(.body)
                                .foregroundStyle(Brand.quietInk(contrast))
                                .frame(width: 24)
                            Text(Words.manageOnWeb)
                                .font(.body)
                                .foregroundStyle(Brand.ink)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        .padding(Spacing.space3)
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                }
            }
            .background(Brand.surface100, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                    .strokeBorder(
                        contrast == .increased ? Brand.borderStrong : Brand.navBorder, lineWidth: Stroke.strokeHairline)
            }
        }
    }

    private func accountFooter(model: AppModel) -> some View {
        let user = model.me?.user
        let status = model.me?.profile.status
        let subtitle: String? =
            if let status, !status.isEmpty {
                status
            } else {
                user?.email
            }
        return Button {
            onDismiss()
            onOpenAccount()
        } label: {
            HStack(spacing: Spacing.space3) {
                drawerAvatar(user: user, deepWork: model.deepWorkEnds != nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: user?.displayName ?? String(localized: Words.openProfile))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    // The status is a second line beside the name; at the accessibility sizes it gives the room to the name.
                    if let subtitle, !dynamicTypeSize.isAccessibilitySize {
                        Text(verbatim: subtitle)
                            .font(.caption)
                            .foregroundStyle(Brand.subtleInk(contrast))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.subtleInk(contrast))
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space3)
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }

    private func drawerAvatar(user: CurrentUser?, deepWork: Bool) -> some View {
        let name = user?.displayName ?? "?"
        let words = name.split(whereSeparator: { $0.isWhitespace })
        let initials =
            words.count >= 2
            ? String([words.first?.first, words.last?.first].compactMap { $0 }).uppercased()
            : String(name.prefix(1)).uppercased()
        return ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(Brand.avatar(for: user?.id.value ?? "me"))
                .frame(width: 38, height: 38)
                .overlay {
                    Text(verbatim: initials.isEmpty ? "?" : initials)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Brand.ink)
                        // The circle does not grow with the text size, so its initials stop where they still fit in it.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            Circle()
                .fill(deepWork ? Brand.warning : Brand.success)
                .frame(width: 11, height: 11)
                .overlay {
                    Circle().strokeBorder(Brand.navSurface, lineWidth: 2)
                }
        }
    }

    private func choiceLabel(_ candidate: Workspace, in choices: [Workspace]) -> String {
        choices.contains { $0.id != candidate.id && $0.name == candidate.name }
            ? String(localized: Words.workspaceWithAddress(candidate.name, candidate.slug)) : candidate.name
    }

    private func roleLabel(_ role: UserRole) -> LocalizedStringResource {
        switch role {
        case .owner: Words.workspaceOwner
        case .admin: Words.workspaceAdmin
        case .member, .unknown: Words.workspaceMember
        }
    }
}

/// A workspace's tile: its initials on its own tone, or on the accent when it is the one in use.
struct WorkspaceMonogram: View {
    let workspace: Workspace
    let selected: Bool
    let side: CGFloat

    private var initials: String { Self.initials(of: workspace) }

    /// Two letters that stand for the workspace: its first two words' initials, or the start of its one word.
    static func initials(of workspace: Workspace) -> String {
        let words = workspace.name.split(whereSeparator: { $0.isWhitespace })
        let letters =
            words.count >= 2
            ? String([words[0].first, words[1].first].compactMap { $0 })
            : String(workspace.name.prefix(2))
        return letters.isEmpty ? "P" : letters.uppercased()
    }

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
            .fill(selected ? Brand.accent : Brand.avatar(for: workspace.id.value))
            .frame(width: side, height: side)
            .overlay {
                Text(verbatim: initials)
                    .font(
                        side < 36
                            ? .caption.weight(.bold)
                            : (side < 40 ? .footnote.weight(.bold) : .subheadline.weight(.bold))
                    )
                    .foregroundStyle(selected ? Brand.onAccent : Brand.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    // The tile does not grow with the text size, so its initials stop where they still fit in it.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
    }
}
