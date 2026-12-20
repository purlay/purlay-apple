import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A project's Timeline: its items on their days under a scale (D-397, D-398, D-407, D-408, D-412). The outline holds still on
/// the left while the days scroll sideways under a sticky scale. Arrows between blockers and the Critical path are the web's
/// alone: the contract has no endpoint for an item's links.
struct ProjectTimelineView: View {
    let model: AppModel
    let projectID: Uuid
    let items: [WorkItem]
    let statuses: [ProjectStatus]
    @Bindable var viewModel: ProjectsViewModel
    let availableWidth: CGFloat
    let isCompact: Bool
    let onInspect: (WorkItem) -> Void
    /// The page's word after a move or a copy, shown at the foot of the screen.
    @Binding var notice: ProjectsUndoNotice?

    @State private var zoom: TimelineZoom = .week
    @State private var showsTray = false
    @State private var collapsed: Set<Uuid> = []
    @State private var plan: TimelinePlan?
    @State private var scroll = TimelineScrollState()
    @State private var position = ScrollPosition()
    /// The day to hold in place once a zoom is drawn, and how far across the grid: the middle for a button or a key, the
    /// fingers for a pinch.
    @State private var pendingCenter: (day: Int, fraction: CGFloat)?
    /// The grid's drawn width, to know when a new zoom's width has been laid out.
    @State private var contentWidth: CGFloat = 0
    @State private var hasPlacedToday = false
    /// The row a key walked to, focused once the scroll that brings it into sight has landed: a row the lazy stack has
    /// not built yet cannot take the focus.
    @State private var pendingFocus: Uuid?
    /// The item whose days the dates sheet sets.
    @State private var datesItem: WorkItemDaysTarget?
    @FocusState private var focusedRow: Uuid?

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = Size.sizeTimelineRow
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = Size.sizeTimelineBar
    @ScaledMetric(relativeTo: .caption) private var headHeight: CGFloat = Size.sizeTimelineHead
    @ScaledMetric(relativeTo: .body) private var trayRowHeight: CGFloat = Size.sizeTimelineTrayRow

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.undoManager) private var undoManager
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// From this width the tray stands beside the grid; narrower, under it.
    private static let trayBesideFrom: CGFloat = 900

    /// A phone's outline is narrower, so the chart has the room, and grows with an accessibility text size so titles stay
    /// readable (A11Y-03).
    private var outlineWidth: CGFloat {
        TimelineOutline.width(
            base: isCompact ? Size.sizeTimelineOutlinePhone : Size.sizeTimelineOutline, isCompact: isCompact,
            availableWidth: availableWidth, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

    /// The week the scale counts starts as the language says (D-397), 0 for Sunday.
    private var weekStart: Int { (calendar.firstWeekday - 1 + 7) % 7 }

    private var planKey: PlanKey {
        PlanKey(items: items, today: model.projectsTodayKey, zoom: zoom, weekStart: weekStart, collapsed: collapsed)
    }

    /// Dates are the members'; a guest reads the Timeline and is told so (D-398, D-407).
    private var mayChange: Bool { model.mayChangeWorkItems }

    private var statusByID: [Uuid: ProjectStatus] {
        Dictionary(statuses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    var body: some View {
        Group {
            if isCompact {
                pinnedLayout
            } else {
                standardLayout
            }
        }
        .sheet(item: $datesItem) { target in
            WorkItemDatesSheet(
                item: target.item, itemKey: key(for: target.item), todayKey: model.projectsTodayKey
            ) { dates in
                commit(target.item.id, to: dates)
            }
        }
        .onChange(of: planKey, initial: true) { _, key in
            remakePlan(key)
        }
        .onKeyPress(phases: .down) { press in
            handleKey(press)
        }
    }

    /// A wide screen: the controls, then a card whose rows scroll under its own scale.
    private var standardLayout: some View {
        VStack(alignment: .leading, spacing: Spacing.space3) {
            toolbar
            guestNote
            if let plan {
                content(plan)
            }
        }
    }

    /// A phone: the page scrolls the rows (the title takes its place in the bar as on the other views), and the controls
    /// and the scale stay pinned under the bar while it does (TL-1, TL-2).
    private var pinnedLayout: some View {
        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                VStack(alignment: .leading, spacing: Spacing.space3) {
                    guestNote
                    if let plan {
                        content(plan)
                    }
                }
                .padding(.top, Spacing.space2)
            } header: {
                VStack(alignment: .leading, spacing: 0) {
                    toolbar
                        .padding(.vertical, Spacing.space2)
                    if let plan, plan.hasDates {
                        head(plan, speech: TimelineSpeech(locale: locale, today: plan.today))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.workPage)
            }
        }
    }

    @ViewBuilder
    private var guestNote: some View {
        if !mayChange && model.me != nil {
            Label {
                Text(ProjectsWords.timelineGuestNote)
            } icon: {
                Image(systemName: "eye")
            }
            .font(.footnote)
            .foregroundStyle(Brand.inkMuted)
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space2) {
                zoomPicker
                todayButton(iconOnly: false)
                Spacer(minLength: Spacing.space2)
                trayToggle
            }
            // A phone keeps the three on one line, so the plan starts higher (IPD-06): the zoom becomes a menu and Go to
            // Today its icon, which VoiceOver still reads by name.
            HStack(spacing: Spacing.space2) {
                zoomMenu
                todayButton(iconOnly: true)
                Spacer(minLength: Spacing.space2)
                trayToggle
            }
            // At a large text size nothing fits a line: each control takes its own line, so none runs off the screen
            // (A11Y-08).
            VStack(alignment: .leading, spacing: Spacing.space2) {
                zoomMenu
                todayButton(iconOnly: false)
                trayToggle
            }
        }
    }

    /// The zoom as a menu, where the segments do not fit: a chip like the filters' at a full touch target, with the
    /// zoom in use as its words.
    private var zoomMenu: some View {
        PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 176) { isOpen in
            ProjectsMenuChipLabel(isActive: isOpen, compact: true, minHeight: zoomMenuMinHeight) {
                HStack(spacing: Spacing.space1) {
                    Text(title(of: zoom))
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isOpen)
                        .accessibilityHidden(true)
                }
            }
        } content: { dismiss in
            ForEach(TimelineZoom.allCases, id: \.self) { option in
                PurlayDropdownItem(isSelected: zoom == option) {
                    setZoom(option)
                    dismiss()
                } label: {
                    Text(title(of: option))
                }
            }
        }
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        .accessibilityLabel(Text(ProjectsWords.timelineZoom))
        .accessibilityValue(Text(title(of: zoom)))
    }

    private var zoomMenuMinHeight: Double {
        #if os(macOS)
        return Size.sizeControl
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var zoomPicker: some View {
        PurlaySegmentedPill(TimelineZoom.allCases, selection: Binding(get: { zoom }, set: { setZoom($0) })) { option in
            Text(title(of: option))
        }
        .accessibilityLabel(Text(ProjectsWords.timelineZoom))
        .fixedSize()
    }

    private func todayButton(iconOnly: Bool) -> some View {
        Button(action: scrollToToday) {
            Label {
                Text(ProjectsWords.timelineGoToToday)
            } icon: {
                Image(systemName: "calendar.day.timeline.left")
            }
            .labelStyle(WordsOrIconLabelStyle(iconOnly: iconOnly))
        }
        .purlayActionButton(.secondary, compact: true, shape: iconOnly ? .circle : .capsule)
        .help(Text(ProjectsWords.timelineGoToToday))
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }

    private var trayToggle: some View {
        NoDatesToggle(isOn: $showsTray, count: plan?.undated.count ?? 0)
    }

    private func title(of zoom: TimelineZoom) -> LocalizedStringResource {
        switch zoom {
        case .day: ProjectsWords.timelineZoomDay
        case .week: ProjectsWords.timelineZoomWeek
        case .month: ProjectsWords.timelineZoomMonth
        case .quarter: ProjectsWords.timelineZoomQuarter
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ plan: TimelinePlan) -> some View {
        let speech = TimelineSpeech(locale: locale, today: plan.today)
        if !plan.hasDates {
            ProjectsEmptyStateCard(
                systemImage: "chart.bar.xaxis",
                title: ProjectsWords.timelineEmptyTitle,
                description: ProjectsWords.timelineEmptyBody)
            if !plan.undated.isEmpty {
                tray(plan)
            }
        } else if showsTray && availableWidth >= Self.trayBesideFrom {
            HStack(alignment: .top, spacing: Spacing.space3) {
                grid(plan, speech: speech)
                tray(plan)
                    .frame(width: Size.sizeTimelineTray)
            }
        } else {
            grid(plan, speech: speech)
            if showsTray {
                tray(plan)
            }
        }
    }

    private func tray(_ plan: TimelinePlan) -> some View {
        TimelineTrayView(
            items: plan.undated,
            itemKey: key(for:),
            rowHeight: trayRowHeight,
            maxListHeight: trayRowHeight * 8,
            onOpen: onInspect,
            onCopyID: copyID)
    }

    @ViewBuilder
    private func grid(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        if isCompact {
            pageScrolledGrid(plan, speech: speech)
        } else {
            card(plan, speech: speech)
        }
    }

    /// The outline's head and the scale over the days: one line that holds still over the rows.
    private func head(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        HStack(spacing: 0) {
            outlineHead(count: plan.rows.count)
            TimelineScaleHeader(
                geometry: plan.geometry, zoom: zoom, today: plan.today, weekStart: plan.weekStart, speech: speech,
                scroll: scroll)
        }
        .frame(height: headHeight)
    }

    /// The rows, the outline held at the left while the days scroll sideways.
    private func rows(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        let statusByID = statusByID
        let canDrag = !isCompact
        let mayChange = mayChange
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(plan.rows) { row in
                TimelineRowView(
                    row: row,
                    itemKey: key(for: row.item),
                    status: row.item.statusId.flatMap { statusByID[$0] },
                    geometry: plan.geometry,
                    outlineWidth: outlineWidth,
                    rowHeight: rowHeight,
                    barHeight: barHeight,
                    canDrag: canDrag,
                    isCompact: isCompact,
                    mayChange: mayChange,
                    speech: speech,
                    focus: $focusedRow,
                    onOpen: { open(row.id) },
                    onToggle: { toggle(row.id) },
                    onCopyID: { copyID(row.item) },
                    onCopyLink: link(for: row.item).map { url in { copyLink(url, of: row.item) } },
                    onCommit: { commit(row.id, to: $0) },
                    onMoveToToday: { moveToToday(row.id) },
                    onChangeDates: { datesItem = current(row.id).map(WorkItemDaysTarget.init) })
            }
        }
        .frame(width: outlineWidth + plan.geometry.width, alignment: .leading)
    }

    private func backdrop(_ plan: TimelinePlan, followsPage: Bool) -> some View {
        TimelineGridBackdrop(
            geometry: plan.geometry, zoom: zoom, today: plan.today, weekStart: plan.weekStart,
            rowCount: plan.rows.count, rowHeight: rowHeight, followsPage: followsPage, scroll: scroll
        )
        .padding(.leading, outlineWidth)
    }

    /// The grid's scroll view with what every screen gives it: where it is scrolled to, the pinch that steps the zoom
    /// keeping the day under the fingers (D-398), and what it reports of its scroll.
    private func chart(_ scrollView: some View) -> some View {
        scrollView
            .scrollPosition($position)
            .scrollIndicators(.automatic)
            .simultaneousGesture(
                MagnifyGesture().onEnded { value in
                    pinch(value.magnification, at: value.startLocation.x)
                }
            )
            .onScrollGeometryChange(for: TimelineScrollGeometry.self) { proxy in
                TimelineScrollGeometry(
                    visible: CGRect(origin: proxy.contentOffset, size: proxy.containerSize),
                    contentWidth: proxy.contentSize.width)
            } action: { _, now in
                scroll.offset = now.visible.origin
                scroll.viewport = now.visible.size
                contentWidth = now.contentWidth
                placeTodayOnce()
                placePendingCenter()
                if let id = pendingFocus {
                    pendingFocus = nil
                    focusedRow = id
                }
            }
    }

    /// A wide screen: the head and a grid that scrolls both ways inside a card, as tall as the page leaves it.
    private func card(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        let contentHeight = CGFloat(plan.rows.count) * rowHeight
        return VStack(spacing: 0) {
            head(plan, speech: speech)
            ZStack(alignment: .topLeading) {
                backdrop(plan, followsPage: false)
                chart(ScrollView([.horizontal, .vertical]) { rows(plan, speech: speech) })
            }
            .containerRelativeFrame(.vertical, alignment: .top) { length, _ in
                // A wide screen keeps the page's head in sight while the grid scrolls.
                min(contentHeight + Stroke.strokeHairline, max(length * 0.72, rowHeight * 6))
            }
        }
        .background(Brand.workSurface)
        .clipShape(.rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                    lineWidth: Stroke.strokeHairline)
        }
    }

    /// A phone: the grid scrolls sideways only, its full height, and the page scrolls it up and down under the pinned head.
    /// Its backdrop draws just the rows the page shows, so a long project never needs a screen-high canvas.
    private func pageScrolledGrid(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        chart(ScrollView(.horizontal) { rows(plan, speech: speech) })
            .background(alignment: .top) { backdrop(plan, followsPage: true) }
            .onGeometryChange(for: ClosedRange<CGFloat>.self) { [margin = rowHeight * 3] proxy in
                TimelineRowsWindow.inSight(
                    rows: proxy.frame(in: .scrollView(axis: .vertical)),
                    page: proxy.bounds(of: .scrollView(axis: .vertical))?.height ?? 0, margin: margin)
            } action: { sight in
                scroll.rowsInSight = sight
            }
            .background(Brand.workSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Brand.workDivider).frame(height: Stroke.strokeHairline)
            }
    }

    private func outlineHead(count: Int) -> some View {
        HStack(spacing: Spacing.space1_5) {
            Text(ProjectsWords.timelineOutline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
                .fixedSize()
            // The count gives way at an accessibility text size, so "Item" is never broken.
            if !dynamicTypeSize.isAccessibilitySize {
                Text(ProjectsWords.itemsCount(count))
                    .font(.caption)
                    .foregroundStyle(Brand.inkSubtle)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.space3)
        .frame(width: outlineWidth, height: headHeight)
        .background(Brand.workHead)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Brand.workDivider).frame(width: Stroke.strokeHairline)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Brand.workDivider).frame(height: Stroke.strokeHairline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Acts

    private func remakePlan(_ key: PlanKey) {
        let made = TimelinePlan.make(
            items: key.items, todayKey: key.today, zoom: key.zoom, weekStart: key.weekStart,
            collapsed: key.collapsed)
        plan = made
        placePendingCenter()
        if let focused = focusedRow, !made.rows.contains(where: { $0.id == focused }) {
            focusedRow = nil
        }
    }

    /// Changes the zoom and keeps a day in sight (IPD-14): the one under the fingers for a pinch, else the focused bar's,
    /// today's when it is in sight, or the middle of what was.
    private func setZoom(_ next: TimelineZoom, holding held: (day: Int, fraction: CGFloat)? = nil) {
        guard next != zoom else { return }
        if let held {
            pendingCenter = held
        } else if let plan {
            let gridWidth = max(0, scroll.viewport.width - outlineWidth)
            // A grid narrower than its viewport ends before the viewport does: what is in sight stops at its last day.
            let first = max(plan.geometry.first, plan.geometry.day(at: max(0, scroll.offset.x)))
            let last = min(plan.geometry.last, plan.geometry.day(at: max(0, scroll.offset.x) + gridWidth))
            let focusedDay = focusedRow.flatMap { id in plan.rows.first { $0.id == id }?.span?.start }
            let day = TimelineZoomAnchor.day(focused: focusedDay, today: plan.today, visible: first...max(first, last))
            pendingCenter = (day, 0.5)
        }
        zoom = next
    }

    private func pinch(_ magnification: CGFloat, at x: CGFloat) {
        guard let plan else { return }
        let next = zoom.afterPinch(magnification)
        let gridWidth = max(1, scroll.viewport.width - outlineWidth)
        let intoGrid = min(gridWidth, max(0, x - outlineWidth))
        let day = plan.geometry.day(at: scroll.offset.x + intoGrid)
        setZoom(next, holding: (day, intoGrid / gridWidth))
    }

    /// Once the new zoom's grid has its width, the kept day is brought back to its place (IPD-14). Scrolling before the
    /// width is laid out lands on a clamped, wrong place.
    private func placePendingCenter() {
        guard let held = pendingCenter, let plan else { return }
        let expected = outlineWidth + plan.geometry.width
        guard abs(contentWidth - expected) < 1 else { return }
        pendingCenter = nil
        scrollGrid(to: held.day, at: held.fraction, in: plan.geometry)
    }

    private func moveToToday(_ id: Uuid) {
        guard let item = current(id), let plan else { return }
        let dates = WorkItemDays(startsOn: item.startsOn, dueOn: item.dueOn)
        guard let next = TimelineMove.placed(dates, on: plan.today) else { return }
        commit(id, to: next)
    }

    private func scrollToToday() {
        guard let plan else { return }
        scrollGrid(to: plan.today, at: 1.0 / 3.0, in: plan.geometry)
    }

    /// The first time the grid knows its size, today is brought into sight a third of the way in.
    private func placeTodayOnce() {
        guard !hasPlacedToday, scroll.viewport.width > 0, plan != nil else { return }
        hasPlacedToday = true
        scrollToToday()
    }

    /// Scrolls so `day` stands `fraction` of the way across the part of the grid the outline leaves.
    private func scrollGrid(to day: Int, at fraction: CGFloat, in geometry: TimelineGeometry) {
        let gridWidth = max(0, scroll.viewport.width - outlineWidth)
        let farthest = max(0, outlineWidth + geometry.width - scroll.viewport.width)
        let x = min(farthest, max(0, geometry.x(day) + geometry.dayWidth / 2 - gridWidth * fraction))
        scrollChart(x: x, y: scroll.offset.y)
    }

    /// Scrolls the grid; a phone's scrolls sideways only, its rows being the page's.
    private func scrollChart(x: CGFloat, y: CGFloat) {
        if isCompact {
            position.scrollTo(x: x)
        } else {
            position.scrollTo(point: CGPoint(x: x, y: y))
        }
    }

    /// The height of rows in sight: the grid's own view less its head, or the part of the page's.
    private var rowsHeightInSight: CGFloat {
        if isCompact {
            return scroll.rowsInSight.upperBound - scroll.rowsInSight.lowerBound
        }
        return scroll.viewport.height - headHeight
    }

    /// Scrolls the least that brings a row into sight, and its bar's start when the bar is out of sight sideways; false
    /// when it was in sight already.
    private func reveal(_ index: Int, in plan: TimelinePlan) -> Bool {
        let top = CGFloat(index) * rowHeight
        let height = max(rowHeight, rowsHeightInSight)
        var y = scroll.offset.y
        // On a phone the page scrolls the rows into sight when one takes the focus, so only the days are moved here.
        if !isCompact {
            if top < y {
                y = top
            } else if top + rowHeight > y + height {
                y = top + rowHeight - height
            }
        }
        var x = scroll.offset.x
        if let start = plan.rows[index].span?.start ?? plan.rows[index].rollup?.start {
            let gridWidth = max(0, scroll.viewport.width - outlineWidth)
            let barX = plan.geometry.x(start)
            if barX < x || barX > x + gridWidth - plan.geometry.dayWidth {
                let farthest = max(0, outlineWidth + plan.geometry.width - scroll.viewport.width)
                x = min(farthest, max(0, barX - gridWidth / 3))
            }
        }
        guard x != scroll.offset.x || y != scroll.offset.y else { return false }
        scrollChart(x: x, y: y)
        return true
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // Arrows on a Mac carry the numeric pad and function flags; only the keys a person holds count.
        let held = press.modifiers.intersection([.shift, .command, .option, .control])
        if held.isEmpty, let walk = walkKey(press.key) {
            return walkOutline(walk)
        }
        if held.isEmpty, press.key == .return, let focusedRow {
            open(focusedRow)
            return .handled
        }
        guard held.subtracting(.shift).isEmpty else { return .ignored }
        switch press.characters {
        case "t", "T":
            scrollToToday()
        case "+", "=":
            setZoom(zoom.closer)
        case "-", "−", "_":
            setZoom(zoom.farther)
        default:
            return .ignored
        }
        return .handled
    }

    private func walkKey(_ key: KeyEquivalent) -> TimelineWalkKey? {
        switch key {
        case .upArrow: .up
        case .downArrow: .down
        case .home: .home
        case .end: .end
        case .pageUp: .pageUp
        case .pageDown: .pageDown
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
    }

    /// The keys walk the outline as the List's tree is walked (D-398); a bar's own Left and Right, which move it, come
    /// first and reach here only when they moved nothing.
    private func walkOutline(_ key: TimelineWalkKey) -> KeyPress.Result {
        guard let plan else { return .ignored }
        let page = max(1, Int(rowsHeightInSight / max(rowHeight, 1)) - 1)
        switch TimelineWalk.after(key, from: focusedRow, rows: plan.rows, page: page) {
        case .focus(let id):
            if let index = plan.rows.firstIndex(where: { $0.id == id }), reveal(index, in: plan) {
                pendingFocus = id
            } else {
                focusedRow = id
            }
        case .toggle(let id):
            toggle(id)
        case .none:
            return .ignored
        }
        return .handled
    }

    private func toggle(_ id: Uuid) {
        if collapsed.contains(id) {
            collapsed.remove(id)
        } else {
            collapsed.insert(id)
        }
    }

    private func key(for item: WorkItem) -> String? {
        viewModel.formattedKey(for: item, projects: model.projects)
    }

    private func current(_ id: Uuid) -> WorkItem? {
        model.workItemsByProject[projectID]?.first { $0.id == id } ?? items.first { $0.id == id }
    }

    private func open(_ id: Uuid) {
        guard let item = current(id) else { return }
        onInspect(item)
    }

    private func copyID(_ item: WorkItem) {
        guard let key = key(for: item) else { return }
        PurlayPasteboard.copy(key)
        say(ProjectsUndoNotice(message: ProjectsWords.timelineCopied(key), undo: nil))
    }

    /// The item's address on the web, the one a notice about it opens (D-417's Copy link).
    private func link(for item: WorkItem) -> URL? {
        model.webURL(.workItem(item.id))
    }

    private func copyLink(_ url: URL, of item: WorkItem) {
        PurlayPasteboard.copy(url.absoluteString)
        say(ProjectsUndoNotice(message: ProjectsWords.timelineLinkCopied(key(for: item) ?? item.title), undo: nil))
    }

    private func commit(_ id: Uuid, to dates: WorkItemDays) {
        let mover = WorkItemDayMover(model: model, projectID: projectID, undoManager: undoManager)
        Task { @MainActor in
            guard let move = await mover.move(id, to: dates) else { return }
            let name = key(for: move.item) ?? move.item.title
            say(ProjectsUndoNotice(message: ProjectsWords.timelineDatesChanged(name), undo: move.undo))
        }
    }

    private func say(_ next: ProjectsUndoNotice) {
        notice = next
        AccessibilityNotification.Announcement(String(localized: next.message)).post()
    }
}

/// The item the dates sheet is open for.
private struct WorkItemDaysTarget: Identifiable {
    let item: WorkItem
    var id: Uuid { item.id }
}

/// What the grid's scroll view reports: the part in sight and how wide the drawn days are.
private struct TimelineScrollGeometry: Equatable {
    let visible: CGRect
    let contentWidth: CGFloat
}

/// What the plan is made from: when none of it changed, neither did the plan.
private struct PlanKey: Equatable {
    let items: [WorkItem]
    let today: String
    let zoom: TimelineZoom
    let weekStart: Int
    let collapsed: Set<Uuid>
}
