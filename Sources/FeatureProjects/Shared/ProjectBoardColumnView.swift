import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A Board column (D-418, D-421): a neutral well with its status's pill, count and work-in-progress meter at the top (D-396),
/// its cards white on it, a dashed place when empty, a menu that folds it into a strip and sets its limit, and a drop target
/// for carried cards that says when it is full. Cards are chosen with ⌘ or ⇧ and a click at a desk, or from their menu and
/// then a tap on a touch screen (D-416).
struct ProjectBoardColumnView: View {
    let status: ProjectStatus?
    let items: [WorkItem]
    let allStatuses: [ProjectStatus]
    let projects: [Project]
    let model: AppModel
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void
    let onToggleComplete: (WorkItem) -> Void
    let onMoveStatus: (WorkItem, ProjectStatus) -> Void
    let onAddItem: () -> Void

    @State private var isAddHovered = false
    @State private var isDropTargeted = false
    @State private var isEditingLimit = false
    @State private var choiceAnchor: Uuid?
    @State private var pendingDelete: [WorkItem] = []
    @State private var flash: Flash?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    /// A short word the column shows for a moment after a refused drop or a copy.
    private enum Flash: Equatable {
        case refused(placesLeft: Int)
        case copied(String)

        var fill: Color {
            switch self {
            case .refused: Brand.wipRefuseFill
            case .copied: Brand.workSurface
            }
        }

        var ink: Color {
            switch self {
            case .refused: Brand.wipRefuseInk
            case .copied: Brand.ink
            }
        }
    }

    // MARK: - What the column is

    /// The project the column belongs to: the one whose statuses hold this one, else its cards'.
    private var projectID: Uuid? {
        if let status,
            let owner = model.projectDetails.first(where: { $0.value.statuses.contains { $0.id == status.id } })
        {
            return owner.key
        }
        return items.first?.projectId
    }

    private var detail: ProjectDetail? {
        projectID.flatMap { model.projectDetails[$0] }
    }

    private var projectItems: [WorkItem] {
        projectID.flatMap { model.workItemsByProject[$0] } ?? items
    }

    private var meter: WipMeter? {
        guard let status else { return nil }
        let count = WipMeter.cards(in: projectItems, statusID: status.id, types: detail?.types ?? [])
        return WipMeter(count: count, limit: status.wipLimit, mode: status.wipMode)
    }

    /// Some column of the Board has a limit, so every head holds the meter's line and the cards start at one height.
    private var boardHasLimit: Bool {
        allStatuses.contains { $0.wipLimit != nil }
    }

    private var foldKey: String? {
        projectID.map { ProjectBoardRules.foldKey(projectID: $0, statusID: status?.id) }
    }

    private var isFolded: Bool {
        foldKey.map(viewModel.isGroupCollapsed) ?? false
    }

    /// The chosen cards this Board draws, in drawn order (`ProjectBoardRules.chosenOnBoard`).
    private var chosenHere: [Uuid] {
        guard !viewModel.selectedItemIDs.isEmpty else { return [] }
        let drawn = viewModel.filteredItems(
            projectItems, projects: projects, currentUserID: model.me?.user.id, todayKey: model.projectsTodayKey)
        return ProjectBoardRules.chosenOnBoard(chosen: viewModel.selectedItemIDs, drawn: drawn) { statusID in
            guard let projectID else { return false }
            return viewModel.isGroupCollapsed(ProjectBoardRules.foldKey(projectID: projectID, statusID: statusID))
        }
    }

    private var columnTone: PurlayTone {
        status.map { ProjectToneMapping.tone(for: $0.tone) } ?? .neutral
    }

    private var statusName: String {
        status?.name ?? String(localized: ProjectsWords.openWork)
    }

    private var statusGlyph: String {
        status.map { ProjectToneMapping.systemImage(for: $0.glyph) } ?? "circle"
    }

    private var myMembership: Membership? {
        guard let workspace = model.workspace else { return nil }
        return model.me?.memberships.first { $0.workspace.id == workspace.id }
    }

    /// A guest sees the Board and changes nothing on it (the server's `requireWriter`).
    private var mayChangeItems: Bool {
        guard model.me != nil else { return false }
        if case .guest? = myMembership?.access { return false }
        return true
    }

    private var maySetLimit: Bool {
        status != nil && mayChangeItems
            && ProjectBoardRules.maySetWipLimit(
                userID: model.me?.user.id, leadID: detail?.leadId, role: model.workspaceRole)
    }

    /// The column takes no card past a refusing limit that is reached: the drop target says so while a card is over it.
    private var isFullForDrops: Bool {
        guard let meter, meter.refuses else { return false }
        return meter.placesLeft == 0
    }

    #if !os(macOS)
    @ScaledMetric(relativeTo: .body) private var textScale: Double = 1
    #endif

    private var columnWidth: Double {
        #if os(macOS)
        return Size.sizeSwitcher
        #else
        let isRegular = horizontalSizeClass == .regular
        let base = isRegular ? Size.sizeSwitcher : Size.sizeBoardColumnNarrow
        // Cards' words grow with the person's text size and the column with them: on iPad up to twice its width, on a
        // phone only as far as one column still fits the screen, so a card is never read through a scroll.
        return min(base * textScale, base * (isRegular ? 2 : 1.2))
        #endif
    }

    private var addButtonMinHeight: Double {
        #if os(macOS)
        return Size.sizeRow
        #else
        return Size.sizeControlTouch
        #endif
    }

    /// A plain click opens a card at a desk even while cards are chosen; on a touch screen a tap chooses while any is.
    private var tapChoosesWhileChoosing: Bool {
        #if os(macOS)
        return false
        #else
        return true
        #endif
    }

    private var lateCount: Int {
        items.filter { viewModel.dueUrgency(for: $0, todayKey: model.projectsTodayKey) == .overdue }.count
    }

    private var estimatedMinutes: Int {
        items.compactMap(\.estimateMinutes).reduce(0, +)
    }

    // MARK: - Body

    var body: some View {
        Group {
            if isFolded {
                BoardFoldedStrip(
                    name: statusName,
                    glyph: statusGlyph,
                    tone: columnTone,
                    count: items.count,
                    meter: meter,
                    onExpand: toggleFold
                )
            } else {
                well
            }
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: Binding(
                get: { !pendingDelete.isEmpty },
                set: { if !$0 { pendingDelete = [] } }
            ),
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                deletePending()
            } label: {
                Text(
                    pendingDelete.count == 1 ? ProjectsWords.deleteItem : ProjectsWords.deleteItems(pendingDelete.count)
                )
            }
            Button(role: .cancel) {
                pendingDelete = []
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            if pendingDelete.count == 1, let only = pendingDelete.first {
                Text(
                    ProjectsWords.deleteNamedItemConfirm(
                        WorkItemCardFormat.deleteName(only, key: viewModel.formattedKey(for: only, projects: projects)))
                )
            } else {
                Text(ProjectsWords.deleteItemsConfirm(pendingDelete.count))
            }
        }
        .task(id: flash) {
            guard flash != nil else { return }
            // A pause the person reads the word in. Cancelled with the view or by the next word, which then stays.
            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                return
            }
            flash = nil
        }
    }

    private var deleteTitle: Text {
        Text(pendingDelete.count == 1 ? ProjectsWords.deleteItem : ProjectsWords.deleteItems(pendingDelete.count))
    }

    private var well: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            head

            let chosen = chosenHere
            LazyVStack(spacing: viewModel.cardDensity == .compact ? Spacing.space1 : Spacing.space2) {
                ForEach(items, id: \.id) { item in
                    card(for: item, chosen: chosen)
                }
            }

            if items.isEmpty {
                BoardEmptyPlace(glyph: statusGlyph, statusName: statusName)
            }

            if mayChangeItems {
                addButton
            }
        }
        .padding(Spacing.space2)
        .frame(width: columnWidth, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(wellFill, in: .rect(cornerRadius: Radius.radius4))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radius4)
                .strokeBorder(wellEdge, lineWidth: isDropTargeted ? Stroke.strokeFocus : Stroke.strokeHairline)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            if let flash {
                flashView(flash)
                    .padding(Spacing.space2)
                    .transition(.opacity)
            }
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isDropTargeted)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: flash)
        .modifier(BoardColumnDrop(enabled: status != nil && mayChangeItems, onDrop: drop, isTargeted: $isDropTargeted))
    }

    private var wellFill: Color {
        guard isDropTargeted else { return Brand.boardWell }
        return isFullForDrops ? PurlayTone.red.boardTint : columnTone.boardTint
    }

    private var wellEdge: Color {
        if isDropTargeted { return isFullForDrops ? Brand.dangerText : Brand.boardDropRing }
        return contrast == .increased ? Brand.borderStrong : Brand.edgeContainer
    }

    // MARK: - Head

    private var head: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            HStack(spacing: Spacing.space1) {
                BoardColumnPill(
                    title: Text(verbatim: statusName),
                    glyph: statusGlyph,
                    tone: columnTone,
                    count: items.count,
                    meter: meter
                )
                .layoutPriority(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(headSentence)
                .accessibilityAddTraits(.isHeader)
                .help(
                    meter.map { Text(verbatim: BoardWipLine.sentence($0)) }
                        ?? Text(ProjectsWords.itemsCount(items.count)))

                Spacer(minLength: 0)

                if mayChangeItems {
                    Button(action: onAddItem) {
                        Label {
                            Text(ProjectsWords.createItem)
                        } icon: {
                            Image(systemName: "plus")
                        }
                    }
                    .labelStyle(.iconOnly)
                    .purlayActionButton(.ghost, compact: true, shape: .circle)
                    .help(Text(ProjectsWords.createItem))
                }

                columnMenu
            }

            summaryLine

            if boardHasLimit {
                BoardWipLine(meter: meter)
            }

            if isDropTargeted && isFullForDrops {
                Label {
                    Text(ProjectsWords.columnFull)
                } icon: {
                    Image(systemName: "lock.fill")
                }
                .purlayFont(Typography.fine, weight: .semibold)
                .foregroundStyle(Brand.dangerText)
            }
        }
        .padding(.horizontal, Spacing.space1)
        .padding(.top, Spacing.space0_5)
        .popover(isPresented: $isEditingLimit, arrowEdge: .bottom) {
            if let status, let projectID {
                BoardWipLimitEditor(status: status, projectID: projectID, model: model) {
                    isEditingLimit = false
                }
                .presentationCompactAdaptation(.popover)
            }
        }
    }

    private var headSentence: Text {
        var parts = [statusName, String(localized: ProjectsWords.itemsCount(items.count))]
        if let meter { parts.append(BoardWipLine.sentence(meter)) }
        return Text(verbatim: parts.joined(separator: ", "))
    }

    /// How many cards are late and their estimate in all, held even when empty so heads keep one height (D-418).
    private var summaryLine: some View {
        HStack(spacing: Spacing.space2) {
            if lateCount > 0 {
                Label {
                    Text(ProjectsWords.overdueItemsCount(lateCount))
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                }
                .foregroundStyle(Brand.dangerText)
            }
            if estimatedMinutes > 0 {
                let time = WorkItemCardFormat.estimate(estimatedMinutes)
                Label {
                    Text(verbatim: time)
                } icon: {
                    Image(systemName: "clock")
                }
                .foregroundStyle(Brand.inkMuted)
                .accessibilityLabel(Text(ProjectsWords.estimatedAt(time)))
            }
        }
        .purlayFont(Typography.fine, weight: .medium)
        .monospacedDigit()
        .lineLimit(1)
        .frame(minHeight: Spacing.space4, alignment: .leading)
    }

    private var columnMenu: some View {
        Menu {
            if mayChangeItems {
                Button(action: onAddItem) {
                    Label {
                        Text(ProjectsWords.createItem)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
            }
            if maySetLimit {
                Button {
                    isEditingLimit = true
                } label: {
                    Label {
                        Text(ProjectsWords.wipLimitMenu)
                    } icon: {
                        Image(systemName: "gauge.with.dots.needle.67percent")
                    }
                }
            }
            if foldKey != nil {
                Button(action: toggleFold) {
                    Label {
                        Text(ProjectsWords.collapseColumn)
                    } icon: {
                        Image(systemName: "sidebar.squares.left")
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .purlayFont(Typography.control, weight: .semibold)
                .foregroundStyle(Brand.inkMuted)
                .frame(minWidth: addButtonMinHeight, minHeight: addButtonMinHeight)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text(ProjectsWords.columnOptions))
        .help(Text(ProjectsWords.columnOptions))
    }

    private var addButton: some View {
        Button(action: onAddItem) {
            HStack(spacing: Spacing.space1_5) {
                Image(systemName: "plus")
                    .purlayFont(Typography.control, weight: .semibold)
                Text(ProjectsWords.createItem)
                    .purlayFont(Typography.control, weight: .medium)
            }
            .foregroundStyle(isAddHovered ? Brand.ink : Brand.inkMuted)
            .frame(maxWidth: .infinity, minHeight: addButtonMinHeight)
            .background(isAddHovered ? Brand.workHover : .clear, in: .rect(cornerRadius: Radius.radius2))
            .contentShape(.rect(cornerRadius: Radius.radius2))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isAddHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isAddHovered)
    }

    /// The word a column says for a moment: a refusal in the refusal red the Board's head uses (with its lock), a copy in
    /// the neutral card style. Its words and mark say what it is, so it is not told by colour alone.
    private func flashView(_ flash: Flash) -> some View {
        HStack(spacing: Spacing.space1_5) {
            switch flash {
            case .refused(let placesLeft):
                Image(systemName: "lock.fill")
                Text(placesLeft == 0 ? ProjectsWords.columnFull : ProjectsWords.columnRoomFor(placesLeft))
            case .copied(let key):
                Image(systemName: "doc.on.doc")
                Text(ProjectsWords.copiedID(key))
            }
        }
        .purlayFont(Typography.fine, weight: .semibold)
        .foregroundStyle(flash.ink)
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space1_5)
        .background(flash.fill, in: .capsule)
        .overlay {
            if case .copied = flash {
                Capsule().strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
            }
        }
        .purlayTokenShadow(Shadows.shadowWorkCard, intensity: 0.12)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Cards

    @ViewBuilder
    private func card(for item: WorkItem, chosen: [Uuid]) -> some View {
        let assignee = ProjectPersonLookup.user(id: item.assigneeId, model: model, projectID: item.projectId)
        let isChosen = chosen.contains(item.id)
        WorkItemCard(
            item: item,
            itemKey: viewModel.formattedKey(for: item, projects: projects),
            assignee: assignee,
            assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
            facts: WorkItemCardFacts(
                item: item,
                urgency: viewModel.dueUrgency(for: item, todayKey: model.projectsTodayKey),
                isBlocked: model.myWorkBlocked[item.id.value] != nil
            ),
            density: viewModel.cardDensity,
            isOpen: model.selectedWorkItem?.id == item.id,
            isChosen: isChosen,
            isChoosing: !chosen.isEmpty,
            onToggleComplete: { onToggleComplete(item) },
            onToggleChoice: { toggleChoice(item) },
            onTap: { tap(item) },
            menuItems: { menuItems(for: item, chosen: chosen) }
        )
        .modifier(
            BoardCardDrag(enabled: mayChangeItems) {
                let chosenNow = chosenHere
                return ProjectBoardRules.draggedIDs(for: item.id, chosen: Set(chosenNow), drawnOrder: chosenNow)
            } preview: {
                dragPreview(for: item, chosen: chosen)
            })
    }

    private func dragPreview(for item: WorkItem, chosen: [Uuid]) -> some View {
        let carried = ProjectBoardRules.draggedIDs(for: item.id, chosen: Set(chosen), drawnOrder: chosen).count
        return Text(verbatim: item.title)
            .purlayFont(Typography.body, weight: .semibold)
            .foregroundStyle(Brand.ink)
            .lineLimit(2)
            .padding(Spacing.space3)
            .frame(width: columnWidth - Spacing.space4, alignment: .leading)
            .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radius2))
            .overlay(alignment: .topTrailing) {
                if carried > 1 {
                    Text(verbatim: carried.formatted())
                        .purlayFont(Typography.fine, weight: .bold)
                        .monospacedDigit()
                        .foregroundStyle(Brand.onAccent)
                        .padding(.horizontal, Spacing.space1_5)
                        .frame(minHeight: Size.sizeCountS + Spacing.space1)
                        .background(Brand.accent, in: .capsule)
                        .offset(x: Spacing.space1_5, y: -Spacing.space1_5)
                }
            }
    }

    @ViewBuilder
    private func menuItems(for item: WorkItem, chosen: [Uuid]) -> some View {
        let targetIDs = ProjectBoardRules.menuTargets(for: item.id, chosen: Set(chosen))
        let targets = projectItems.filter { targetIDs.contains($0.id) }
        let isMany = targets.count > 1
        let isChosen = chosen.contains(item.id)
        let keys = targets.compactMap { viewModel.formattedKey(for: $0, projects: projects) }

        if !isMany {
            Button {
                onInspect(item)
            } label: {
                Label {
                    Text(ProjectsWords.openItem)
                } icon: {
                    Image(systemName: "arrow.up.forward.square")
                }
            }
            if mayChangeItems {
                Button {
                    onToggleComplete(item)
                } label: {
                    Label {
                        Text(item.state == .done ? ProjectsWords.reopenItem : ProjectsWords.markDone)
                    } icon: {
                        Image(systemName: item.state == .done ? "arrow.uturn.backward.circle" : "checkmark.circle")
                    }
                }
            }
        }
        if mayChangeItems, let meID = model.me?.user.id, targets.contains(where: { $0.assigneeId != meID }) {
            Button {
                assign(targets, to: meID)
            } label: {
                Label {
                    Text(ProjectsWords.assignToMe)
                } icon: {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                }
            }
        }
        if !keys.isEmpty {
            Button {
                copy(keys)
            } label: {
                Label {
                    Text(isMany ? ProjectsWords.copyIDs : ProjectsWords.copyID)
                } icon: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }
        if mayChangeItems && !allStatuses.isEmpty {
            Divider()
            Menu {
                ForEach(allStatuses, id: \.id) { target in
                    Button {
                        move(targets, to: target)
                    } label: {
                        Label {
                            Text(verbatim: target.name)
                        } icon: {
                            Image(
                                systemName: !isMany && target.id == item.statusId
                                    ? "checkmark" : ProjectToneMapping.systemImage(for: target.glyph))
                        }
                    }
                    // A column full under a refusing limit takes none of them, as its drop target says (D-396).
                    .disabled(refuses(target, taking: targets))
                }
            } label: {
                Label {
                    Text(ProjectsWords.moveToStatus)
                } icon: {
                    Image(systemName: "arrow.right.circle")
                }
            }
        }
        if mayChangeItems {
            Divider()
            Button {
                toggleChoice(item)
            } label: {
                Label {
                    Text(isChosen ? ProjectsWords.deselectCard : ProjectsWords.selectCard)
                } icon: {
                    Image(systemName: isChosen ? "circle" : "checkmark.circle")
                }
            }
            if !chosen.isEmpty {
                Button {
                    clearChoice()
                } label: {
                    Label {
                        Text(ProjectsWords.clearSelection)
                    } icon: {
                        Image(systemName: "xmark.circle")
                    }
                }
            }
            Divider()
            Button(role: .destructive) {
                pendingDelete = targets
            } label: {
                Label {
                    Text(isMany ? ProjectsWords.deleteItems(targets.count) : ProjectsWords.deleteItem)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
    }

    // MARK: - Acts

    private func tap(_ item: WorkItem) {
        let held = PurlayPointer.heldModifiers
        if mayChangeItems && held.contains(.shift) {
            chooseRange(to: item)
        } else if mayChangeItems && held.contains(.command) {
            toggleChoice(item)
        } else if tapChoosesWhileChoosing && !chosenHere.isEmpty {
            toggleChoice(item)
        } else {
            onInspect(item)
        }
    }

    private func toggleChoice(_ item: WorkItem) {
        guard mayChangeItems else { return }
        let chosen = chosenHere
        if chosen.contains(item.id) {
            viewModel.toggleSelection(for: item.id)
            if chosen.count == 1 { clearChoice() }
        } else {
            // A choice left from another screen, or of cards no longer drawn, does not join this one.
            if chosen.isEmpty { viewModel.clearSelection() }
            viewModel.selectItems([item.id])
            choiceAnchor = item.id
        }
    }

    private func chooseRange(to item: WorkItem) {
        let range = ProjectBoardRules.range(in: items.map(\.id), anchor: choiceAnchor, to: item.id)
        if chosenHere.isEmpty { viewModel.clearSelection() }
        viewModel.selectItems(range)
        if choiceAnchor == nil || !items.contains(where: { $0.id == choiceAnchor }) { choiceAnchor = item.id }
    }

    private func clearChoice() {
        viewModel.clearSelection()
        choiceAnchor = nil
    }

    private func toggleFold() {
        guard let foldKey else { return }
        viewModel.toggleGroupCollapsed(foldKey)
    }

    /// A move from the menu goes to the server for each card not there yet; a refusal is said by the engine's notice, which
    /// names the status (a drop is refused up front instead, by its target).
    private func move(_ targets: [WorkItem], to target: ProjectStatus) {
        for item in targets where item.statusId != target.id {
            onMoveStatus(item, target)
        }
    }

    /// Whether `target`'s refusing limit turns these cards away: the drop target's rule, so the menu and a drag agree.
    private func refuses(_ target: ProjectStatus, taking targets: [WorkItem]) -> Bool {
        ProjectBoardRules.refuses(
            targets.map(\.id), into: target, projectItems: projectItems, types: detail?.types ?? [])
    }

    private func drop(_ payloads: [String]) -> Bool {
        guard let status else { return false }
        let ids = payloads.flatMap(BoardDragPayload.decode)
        switch ProjectBoardRules.dropDecision(
            draggedIDs: ids, into: status, projectItems: projectItems, types: detail?.types ?? [])
        {
        case .move(let moving):
            for item in projectItems where moving.contains(item.id) {
                onMoveStatus(item, status)
            }
            return true
        case .nothing:
            return false
        case .refused(let placesLeft):
            flash = .refused(placesLeft: placesLeft)
            announce(placesLeft == 0 ? ProjectsWords.columnFull : ProjectsWords.columnRoomFor(placesLeft))
            return false
        }
    }

    private func assign(_ targets: [WorkItem], to userID: Uuid) {
        Task {
            for item in targets where item.assigneeId != userID {
                await model.updateWorkItem(item, assigneeID: .some(userID))
            }
        }
    }

    private func copy(_ keys: [String]) {
        PurlayPasteboard.copy(keys.joined(separator: "\n"))
        let said = keys.joined(separator: ", ")
        flash = .copied(said)
        announce(ProjectsWords.copiedID(said))
    }

    private func deletePending() {
        let doomed = pendingDelete
        pendingDelete = []
        for item in doomed where viewModel.selectedItemIDs.contains(item.id) {
            viewModel.toggleSelection(for: item.id)
        }
        if viewModel.selectedItemIDs.isEmpty { viewModel.clearSelection() }
        Task {
            for item in doomed {
                await model.deleteWorkItem(item)
            }
        }
    }

    private func announce(_ words: LocalizedStringResource) {
        AccessibilityNotification.Announcement(String(localized: words)).post()
    }
}

/// A column takes carried cards, as their ids in text (`BoardDragPayload`), when the person may change items.
private struct BoardColumnDrop: ViewModifier {
    let enabled: Bool
    let onDrop: ([String]) -> Bool
    @Binding var isTargeted: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.dropDestination(for: String.self) { payloads, _ in
                onDrop(payloads)
            } isTargeted: { targeted in
                isTargeted = targeted
            }
        } else {
            content
        }
    }
}

/// A card carries itself, or every chosen card when it is one of them (D-416).
private struct BoardCardDrag<Preview: View>: ViewModifier {
    let enabled: Bool
    let carried: () -> [Uuid]
    @ViewBuilder let preview: () -> Preview

    func body(content: Content) -> some View {
        if enabled {
            content.draggable(BoardDragPayload.encode(carried()), preview: preview)
        } else {
            content
        }
    }
}
