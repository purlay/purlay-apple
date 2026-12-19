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

    @State private var zoom: TimelineZoom = .week
    @State private var showsTray = false
    @State private var collapsed: Set<Uuid> = []
    @State private var plan: TimelinePlan?
    @State private var scroll = TimelineScrollState()
    @State private var position = ScrollPosition()
    @State private var notice: TimelineNotice?
    /// The day to hold in the middle of the grid once a zoom is drawn.
    @State private var pendingCenter: Int?
    @State private var hasPlacedToday = false
    @FocusState private var focusedRow: Uuid?

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = Size.sizeTimelineRow
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = Size.sizeTimelineBar
    @ScaledMetric(relativeTo: .caption) private var headHeight: CGFloat = Size.sizeTimelineHead
    @ScaledMetric(relativeTo: .body) private var trayRowHeight: CGFloat = Size.sizeTimelineTrayRow

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.undoManager) private var undoManager
    @Environment(\.colorSchemeContrast) private var contrast

    /// From this width the tray stands beside the grid; narrower, under it.
    private static let trayBesideFrom: CGFloat = 900

    private var outlineWidth: CGFloat {
        isCompact ? Size.sizeTimelineOutlinePhone : Size.sizeTimelineOutline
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
        .overlay(alignment: .bottom) {
            if let notice {
                noticeBar(notice)
                    .padding(Spacing.space3)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .purlayAnimation(.smooth, value: notice?.id)
        .onChange(of: planKey, initial: true) { _, key in
            remakePlan(key)
        }
        .onKeyPress(phases: .down) { press in
            handleKey(press)
        }
        .task(id: notice?.id) {
            guard let id = notice?.id else { return }
            // A cancelled sleep only means the notice changed or the screen left; either way nothing is owed.
            try? await Task.sleep(for: .seconds(6))
            if notice?.id == id { notice = nil }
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
        }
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
        .fixedSize()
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
        .fixedSize()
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
                                onCommit: { commit(row.id, to: $0) })
                        }
                    }
                    .frame(width: outlineWidth + geometry.width, alignment: .leading)
                }
                .scrollPosition($position)
                .scrollIndicators(.automatic)
                .onScrollGeometryChange(for: CGRect.self) { proxy in
                    CGRect(origin: proxy.contentOffset, size: proxy.containerSize)
                } action: { _, visible in
                    scroll.offset = visible.origin
                    scroll.viewport = visible.size
                    placeTodayOnce()
                }
            }
            .containerRelativeFrame(.vertical, alignment: .top) { length, _ in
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

    private func outlineHead(count: Int) -> some View {
        HStack(spacing: Spacing.space1_5) {
            Text(ProjectsWords.timelineOutline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.ink)
            Text(ProjectsWords.itemsCount(count))
                .font(.caption)
                .foregroundStyle(Brand.inkSubtle)
                .lineLimit(1)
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

    private func noticeBar(_ notice: TimelineNotice) -> some View {
        HStack(spacing: Spacing.space3) {
            Text(notice.message)
                .font(.callout)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo = notice.undo {
                Button {
                    undoMove(undo)
                } label: {
                    Text(ProjectsWords.timelineUndo)
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            }
            Button {
                self.notice = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel(Text(EngineWords.dismiss))
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: Size.sizeToastWide)
        .purlaySurface(.notice, in: .rect(cornerRadius: Radius.radius3))
        .accessibilityElement(children: .contain)
    }

    // MARK: Acts

    private func remakePlan(_ key: PlanKey) {
        let made = TimelinePlan.make(
            items: key.items, todayKey: key.today, zoom: key.zoom, weekStart: key.weekStart,
            collapsed: key.collapsed)
        plan = made
        if let day = pendingCenter {
            pendingCenter = nil
            // The grid takes its new width in this update; the scroll waits for it.
            Task { @MainActor in scrollGrid(to: day, at: 0.5, in: made.geometry) }
        }
        if let focused = focusedRow, !made.rows.contains(where: { $0.id == focused }) {
            focusedRow = nil
        }
    }

    private func setZoom(_ next: TimelineZoom) {
        guard next != zoom else { return }
        if let plan {
            let gridWidth = max(0, scroll.viewport.width - outlineWidth)
            pendingCenter = plan.geometry.day(at: max(0, scroll.offset.x) + gridWidth / 2)
        }
        zoom = next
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
        say(TimelineNotice(message: ProjectsWords.timelineCopied(key), undo: nil))
    }

    private func commit(_ id: Uuid, to dates: TimelineDates) {
        let writer = TimelineDateWriter(model: model, projectID: projectID, undoManager: undoManager)
        Task { @MainActor in
            guard let previous = await writer.change(id, to: dates), let item = writer.current(id) else { return }
            let name = key(for: item) ?? item.title
            say(
                TimelineNotice(
                    message: ProjectsWords.timelineDatesChanged(name),
                    undo: TimelineNotice.Undo(itemID: id, dates: previous)))
        }
    }

    private func undoMove(_ undo: TimelineNotice.Undo) {
        notice = nil
        // The move is the newest thing on the system's stack: undoing it there keeps Redo, and Cmd+Z after it, right.
        if let undoManager, undoManager.canUndo {
            undoManager.undo()
            return
        }
        let writer = TimelineDateWriter(model: model, projectID: projectID, undoManager: undoManager)
        Task { @MainActor in
            _ = await writer.change(undo.itemID, to: undo.dates)
        }
    }

    private func say(_ next: TimelineNotice) {
        notice = next
        AccessibilityNotification.Announcement(String(localized: next.message)).post()
    }
}

/// What the plan is made from: when none of it changed, neither did the plan.
private struct PlanKey: Equatable {
    let items: [WorkItem]
    let today: String
    let zoom: TimelineZoom
    let weekStart: Int
    let collapsed: Set<Uuid>
}

/// A short word after a move or a copy, with the way back for a move.
struct TimelineNotice: Identifiable {
    struct Undo {
        let itemID: Uuid
        let dates: TimelineDates
    }

    let id = UUID()
    let message: LocalizedStringResource
    let undo: Undo?
}
