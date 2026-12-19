import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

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
    /// The day to hold in the middle of the grid once a zoom is drawn.
    @State private var pendingCenter: Int?
    /// The grid's drawn width, to know when a new zoom's width has been laid out.
    @State private var contentWidth: CGFloat = 0
    @State private var hasPlacedToday = false
    /// The item whose days the dates sheet sets.
    @State private var datesItem: TimelineDatesTarget?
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

    /// From this width the tray stands beside the grid; narrower, under it.
    private static let trayBesideFrom: CGFloat = 900

    /// The outline grows with an accessibility text size so titles stay readable (A11Y-03), up to half the screen.
    private var outlineWidth: CGFloat {
        let base = isCompact ? Size.sizeTimelineOutlinePhone : Size.sizeTimelineOutline
        guard dynamicTypeSize.isAccessibilitySize, availableWidth > 0 else { return base }
        return max(base, min(availableWidth * 0.5, base * 1.5))
    }

    /// The week the scale counts starts as the language says (D-397), 0 for Sunday.
    private var weekStart: Int { (calendar.firstWeekday - 1 + 7) % 7 }

    private var planKey: PlanKey {
        PlanKey(items: items, today: model.projectsTodayKey, zoom: zoom, weekStart: weekStart, collapsed: collapsed)
    }

    private var statusByID: [Uuid: ProjectStatus] {
        Dictionary(statuses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space3) {
            toolbar
            if let plan {
                content(plan)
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

    // MARK: Toolbar

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space2) {
                zoomPicker
                todayButton
                Spacer(minLength: Spacing.space2)
                trayToggle
            }
            VStack(alignment: .leading, spacing: Spacing.space2) {
                zoomPicker
                HStack(spacing: Spacing.space2) {
                    todayButton
                    Spacer(minLength: Spacing.space2)
                    trayToggle
                }
            }
            // At a large text size nothing fits a line: the zoom becomes a menu and each control takes its own line,
            // so none runs off the screen (A11Y-08).
            VStack(alignment: .leading, spacing: Spacing.space2) {
                zoomMenu
                todayButton
                trayToggle
            }
        }
    }

    private var zoomMenu: some View {
        Picker(selection: Binding(get: { zoom }, set: setZoom)) {
            ForEach(TimelineZoom.allCases, id: \.self) { option in
                Text(title(of: option)).tag(option)
            }
        } label: {
            Text(ProjectsWords.timelineZoom)
        }
        .pickerStyle(.menu)
        .purlayActionButton(.secondary, compact: true, shape: .capsule)
    }

    private var zoomPicker: some View {
        PurlaySegmentedPill(TimelineZoom.allCases, selection: Binding(get: { zoom }, set: setZoom)) { option in
            Text(title(of: option))
        }
        .accessibilityLabel(Text(ProjectsWords.timelineZoom))
        .fixedSize()
    }

    private var todayButton: some View {
        Button(action: scrollToToday) {
            Label {
                Text(ProjectsWords.timelineGoToToday)
            } icon: {
                Image(systemName: "calendar.day.timeline.left")
            }
        }
        .purlayActionButton(.secondary, compact: true, shape: .capsule)
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }

    private var trayToggle: some View {
        let count = plan?.undated.count ?? 0
        return Toggle(isOn: $showsTray) {
            HStack(spacing: Spacing.space1_5) {
                Image(systemName: "tray")
                    .accessibilityHidden(true)
                Text(ProjectsWords.timelineNoDates)
                PurlayBadge(Text(verbatim: "\(count)"), prominent: showsTray)
                    .accessibilityHidden(true)
            }
        }
        .toggleStyle(.button)
        .purlayActionButton(showsTray ? .primary : .secondary, compact: true, shape: .capsule)
        .accessibilityValue(Text(ProjectsWords.timelineUndatedCount(count)))
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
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

    private func grid(_ plan: TimelinePlan, speech: TimelineSpeech) -> some View {
        let geometry = plan.geometry
        let contentHeight = CGFloat(plan.rows.count) * rowHeight
        let statusByID = statusByID
        let canDrag = !isCompact
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                outlineHead(count: plan.rows.count)
                TimelineScaleHeader(
                    geometry: geometry, zoom: zoom, today: plan.today, weekStart: plan.weekStart, speech: speech,
                    scroll: scroll)
            }
            .frame(height: headHeight)

            ZStack(alignment: .topLeading) {
                TimelineGridBackdrop(
                    geometry: geometry, zoom: zoom, today: plan.today, weekStart: plan.weekStart,
                    rowCount: plan.rows.count, rowHeight: rowHeight, scroll: scroll
                )
                .padding(.leading, outlineWidth)

                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(plan.rows) { row in
                            TimelineRowView(
                                row: row,
                                itemKey: key(for: row.item),
                                status: row.item.statusId.flatMap { statusByID[$0] },
                                geometry: geometry,
                                outlineWidth: outlineWidth,
                                rowHeight: rowHeight,
                                barHeight: barHeight,
                                canDrag: canDrag,
                                speech: speech,
                                focus: $focusedRow,
                                onOpen: { open(row.id) },
                                onToggle: { toggle(row.id) },
                                onCopyID: { copyID(row.item) },
                                onCommit: { commit(row.id, to: $0) },
                                onMoveToToday: { moveToToday(row.id) },
                                onChangeDates: { datesItem = current(row.id).map(TimelineDatesTarget.init) })
                        }
                    }
                    .frame(width: outlineWidth + geometry.width, alignment: .leading)
                }
                .scrollPosition($position)
                .scrollIndicators(.automatic)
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
                }
            }
            .containerRelativeFrame(.vertical, alignment: .top) { length, _ in
                // A phone gives the grid the whole screen once the page above has scrolled away (IPD-06); a wider
                // screen keeps the page's head in sight.
                min(contentHeight + Stroke.strokeHairline, max(length * (isCompact ? 1 : 0.72), rowHeight * 6))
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

    private func setZoom(_ next: TimelineZoom) {
        guard next != zoom else { return }
        if let plan {
            let gridWidth = max(0, scroll.viewport.width - outlineWidth)
            let first = plan.geometry.day(at: max(0, scroll.offset.x))
            let last = plan.geometry.day(at: max(0, scroll.offset.x) + gridWidth)
            let focusedDay = focusedRow.flatMap { id in plan.rows.first { $0.id == id }?.span?.start }
            pendingCenter = TimelineZoomAnchor.day(
                focused: focusedDay, today: plan.today, visible: first...max(first, last))
        }
        zoom = next
    }

    /// Once the new zoom's grid has its width, the kept day is brought to the middle (IPD-14). Scrolling before the
    /// width is laid out lands on a clamped, wrong place.
    private func placePendingCenter() {
        guard let day = pendingCenter, let plan else { return }
        let expected = outlineWidth + plan.geometry.width
        guard abs(contentWidth - expected) < 1 else { return }
        pendingCenter = nil
        scrollGrid(to: day, at: 0.5, in: plan.geometry)
    }

    private func moveToToday(_ id: Uuid) {
        guard let item = current(id), let plan else { return }
        let dates = TimelineDates(startsOn: item.startsOn, dueOn: item.dueOn)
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
        position.scrollTo(x: x)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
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
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(key, forType: .string)
        #else
        UIPasteboard.general.string = key
        #endif
        say(ProjectsUndoNotice(message: ProjectsWords.timelineCopied(key), undo: nil))
    }

    private func commit(_ id: Uuid, to dates: TimelineDates) {
        let writer = TimelineDateWriter(model: model, projectID: projectID, undoManager: undoManager)
        Task { @MainActor in
            guard let previous = await writer.change(id, to: dates), let item = writer.current(id) else { return }
            let name = key(for: item) ?? item.title
            say(
                ProjectsUndoNotice(
                    message: ProjectsWords.timelineDatesChanged(name),
                    undo: { undoMove(id, back: previous) }))
        }
    }

    private func undoMove(_ itemID: Uuid, back dates: TimelineDates) {
        notice = nil
        // The move is the newest thing on the system's stack: undoing it there keeps Redo, and Cmd+Z after it, right.
        if let undoManager, undoManager.canUndo {
            undoManager.undo()
            return
        }
        let writer = TimelineDateWriter(model: model, projectID: projectID, undoManager: undoManager)
        Task { @MainActor in
            _ = await writer.change(itemID, to: dates)
        }
    }

    private func say(_ next: ProjectsUndoNotice) {
        notice = next
        AccessibilityNotification.Announcement(String(localized: next.message)).post()
    }
}

/// The item the dates sheet is open for.
private struct TimelineDatesTarget: Identifiable {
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
