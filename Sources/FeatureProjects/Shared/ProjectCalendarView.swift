import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A project's Calendar: its items on their days, a month or a week (D-397, D-406).
///
/// A month is six weeks, the week starting as the person's language says; each item is a chip on its due day, or a span from
/// its start to its due day while Show spans is on, cut at each week's edge, in its status's tone, a late one with a red
/// edge. A day with more than its week holds says "+n more", which opens the day's list. On a Mac or an iPad a chip is
/// dragged to another day (its days move together, with Undo), an item from No dates is dropped on a day to be due on it,
/// and the keyboard moves the chosen day. A phone gets a month to choose a day from and an agenda.
struct ProjectCalendarView: View {
    let model: AppModel
    let projectID: Uuid
    let items: [WorkItem]
    let statuses: [ProjectStatus]
    @Bindable var viewModel: ProjectsViewModel
    let availableWidth: CGFloat
    let isCompact: Bool
    let onInspect: (WorkItem) -> Void
    let onNewWorkItem: (Uuid?) -> Void
    /// The page's word after a change of days, with its Undo, as the Timeline says it (IPD-09).
    @Binding var notice: ProjectsUndoNotice?

    @SceneStorage("projects.calendar.mode") private var modeName = CalendarMode.month.rawValue
    @SceneStorage("projects.calendar.spans") private var showSpans = true
    @SceneStorage("projects.calendar.tray") private var showTray = false
    @State private var chosenDayState: Int?
    @State private var dayList: CalendarDayListRequest?
    @FocusState private var isGridFocused: Bool

    @Environment(\.undoManager) private var undoManager
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var laneHeight: Double = 22
    @ScaledMetric(relativeTo: .caption) private var dayHeaderHeight: Double = 26
    @ScaledMetric(relativeTo: .caption) private var weekdayHeaderHeight: Double = 28

    // MARK: What is drawn

    private var mode: CalendarMode {
        CalendarMode(rawValue: modeName) ?? .month
    }

    private var isPhone: Bool {
        isCompact || horizontalSizeClass == .compact
    }

    private var firstWeekday: Int {
        calendar.firstWeekday
    }

    private var today: Int {
        CivilDay.number(model.projectsTodayKey)
            ?? CivilDay.number(ProjectDateKey.todayString(timeZoneIdentifier: model.workspaceTimeZone))
            ?? 0
    }

    private var chosenDay: Int {
        chosenDayState ?? today
    }

    private var chosenDayBinding: Binding<Int> {
        Binding(get: { chosenDay }, set: { chosenDayState = $0 })
    }

    private var containerTypeIDs: Set<Uuid> {
        Set((model.projectDetails[projectID]?.types ?? []).filter(\.contains).map(\.id))
    }

    private var format: CalendarFormat {
        CalendarFormat(locale: locale)
    }

    private var context: CalendarContext {
        let projects = model.projects
        return CalendarContext(
            today: today,
            format: format,
            statusesByID: Dictionary(statuses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            canEdit: !isPhone,
            keyFor: { [viewModel] item in viewModel.formattedKey(for: item, projects: projects) }
        )
    }

    private var weekStarts: [Int] {
        if mode == .week && !isPhone {
            return [CivilDay.weekStart(of: chosenDay, firstWeekday: firstWeekday)]
        }
        return CalendarLayout.monthWeekStarts(anchor: chosenDay, firstWeekday: firstWeekday)
    }

    private var title: String {
        if mode == .week && !isPhone {
            let first = CivilDay.weekStart(of: chosenDay, firstWeekday: firstWeekday)
            return String(localized: ProjectsWords.calendarWeekOf(format.medium(first)))
        }
        return format.monthTitle(chosenDay)
    }

    // MARK: Body

    var body: some View {
        let containers = containerTypeIDs
        let isContainer: (WorkItem) -> Bool = { item in item.typeId.map(containers.contains) ?? false }
        let entries = CalendarLayout.entries(items, isContainer: isContainer, showSpans: showSpans)
        let undated = CalendarLayout.undated(items, isContainer: isContainer)
        let context = context
        let actions = makeActions(isContainer: isContainer)
        let weekStarts = weekStarts

        VStack(alignment: .leading, spacing: Spacing.space3) {
            controls(undatedCount: undated.count)
            head

            if isPhone {
                CalendarAgendaView(
                    weekStarts: weekStarts,
                    monthIndex: CivilDay.monthIndex(chosenDay),
                    entries: entries,
                    chosenDay: chosenDayBinding,
                    context: context,
                    actions: actions
                )
                if showTray {
                    CalendarNoDatesTray(items: undated, context: context, actions: actions, maxHeight: nil)
                }
            } else {
                let buckets = CalendarLayout.bucketByWeek(entries, weekStarts: weekStarts)
                if buckets.allSatisfy(\.isEmpty) {
                    emptyNote
                }
                HStack(alignment: .top, spacing: Spacing.space3) {
                    grid(weekStarts: weekStarts, buckets: buckets, entries: entries, context: context, actions: actions)
                    if showTray {
                        CalendarNoDatesTray(
                            items: undated, context: context, actions: actions,
                            maxHeight: Size.sizeCalendarMonth
                        )
                        .frame(width: Size.sizeCalendarDayList)
                    }
                }
            }
        }
    }

    // MARK: Controls and head

    @ViewBuilder
    private func controls(undatedCount: Int) -> some View {
        HStack(spacing: Spacing.space3) {
            if !isPhone {
                Picker(selection: $modeName) {
                    Text(ProjectsWords.calendarMonth).tag(CalendarMode.month.rawValue)
                    Text(ProjectsWords.calendarWeek).tag(CalendarMode.week.rawValue)
                } label: {
                    Text(ProjectsWords.calendarRange)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()

                Toggle(isOn: $showSpans) {
                    Text(ProjectsWords.calendarShowSpans)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .fixedSize()
            }

            Toggle(isOn: $showTray) {
                HStack(spacing: Spacing.space1_5) {
                    Image(systemName: "tray")
                    Text(ProjectsWords.calendarNoDates)
                    PurlayBadge(Text(verbatim: "\(undatedCount)"))
                }
            }
            .toggleStyle(.button)
            .fixedSize()
            .accessibilityValue(Text(ProjectsWords.itemsCount(undatedCount)))

            Spacer(minLength: 0)
        }
    }

    /// The month's title and its arrows on one line; at a large text size the title takes its own line above them, so
    /// it is never cut (A11Y-04).
    private var head: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space2) {
                headTitle(lineLimit: 1)
                    .frame(minWidth: Size.sizeCalendarTitle, alignment: .leading)
                headButtons
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Spacing.space1) {
                headTitle(lineLimit: 2)
                HStack(spacing: Spacing.space2) {
                    headButtons
                    Spacer(minLength: 0)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.space1) {
                headTitle(lineLimit: 2)
                HStack(spacing: Spacing.space2) {
                    pageButtons
                    Spacer(minLength: 0)
                }
                todayButton
            }
        }
    }

    private func headTitle(lineLimit: Int) -> some View {
        Text(verbatim: title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Brand.ink)
            .lineLimit(lineLimit)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var headButtons: some View {
        pageButtons
        todayButton
    }

    @ViewBuilder
    private var pageButtons: some View {
        let page = mode == .week && !isPhone
        Group {
            Button {
                move(.previousPage)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(minWidth: arrowSize, minHeight: arrowSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(Text(page ? ProjectsWords.calendarPreviousWeek : ProjectsWords.calendarPreviousMonth))
            .accessibilityLabel(Text(page ? ProjectsWords.calendarPreviousWeek : ProjectsWords.calendarPreviousMonth))

            Button {
                move(.nextPage)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(minWidth: arrowSize, minHeight: arrowSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(Text(page ? ProjectsWords.calendarNextWeek : ProjectsWords.calendarNextMonth))
            .accessibilityLabel(Text(page ? ProjectsWords.calendarNextWeek : ProjectsWords.calendarNextMonth))
        }
    }

    private var todayButton: some View {
        Group {
            Button {
                chosenDayState = today
            } label: {
                Text(ProjectsWords.calendarToday)
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(.bordered)
            // A small control on the Mac; a touch screen keeps the regular size, a finger's target (A11Y-13).
            #if os(macOS)
            .controlSize(.small)
            #endif
        }
    }

    private var arrowSize: Double {
        #if os(iOS)
        return Size.sizeControlTouch
        #else
        return Size.sizeSmall
        #endif
    }

    private var emptyNote: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            Text(ProjectsWords.calendarEmptyTitle(title))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.ink)
            Text(ProjectsWords.calendarEmptyBody)
                .font(.caption)
                .foregroundStyle(Brand.quietInk(contrast))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The grid

    private func grid(
        weekStarts: [Int], buckets: [[CalendarEntry]], entries: [CalendarEntry], context: CalendarContext,
        actions: CalendarActions
    ) -> some View {
        let trayWidth = showTray ? Size.sizeCalendarDayList + Spacing.space3 : 0
        let width = max(Double(availableWidth) - trayWidth, Size.sizeCalendarDayList)
        let columnWidth = (width / Double(CivilDay.week)).rounded(.down)
        let monthRowHeight = max(Size.sizeCalendarWeek, dayHeaderHeight + laneHeight * 2 + Spacing.space1)
        let monthLanes = CalendarLayout.laneCapacity(
            rowHeight: monthRowHeight, headerHeight: dayHeaderHeight, laneHeight: laneHeight)
        let monthIndex = mode == .month ? CivilDay.monthIndex(chosenDay) : nil
        let layouts = zip(weekStarts, buckets).map { weekStart, bucket in
            CalendarLayout.layoutWeek(
                weekStart: weekStart, entries: bucket, maxLanes: mode == .month ? monthLanes : nil)
        }
        let rowHeights = layouts.map { layout in
            mode == .month
                ? monthRowHeight
                : max(
                    Size.sizeCalendarWeekView - weekdayHeaderHeight,
                    dayHeaderHeight + Double(layout.lanes) * laneHeight + Spacing.space2)
        }

        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(CalendarLayout.days(ofWeek: weekStarts.first ?? chosenDay), id: \.self) { day in
                    Text(verbatim: format.weekdayShort(day))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.subtleInk(contrast))
                        .frame(width: columnWidth, height: weekdayHeaderHeight)
                        .accessibilityHidden(true)
                }
            }
            .background(Brand.workHead)

            ForEach(Array(zip(weekStarts, layouts).enumerated()), id: \.element.0) { index, pair in
                CalendarWeekRow(
                    weekStart: pair.0,
                    layout: pair.1,
                    metrics: CalendarWeekMetrics(
                        columnWidth: columnWidth,
                        rowHeight: rowHeights[index],
                        dayHeaderHeight: dayHeaderHeight,
                        laneHeight: laneHeight,
                        maxLanes: mode == .month ? monthLanes : nil
                    ),
                    monthIndex: monthIndex,
                    chosenDay: chosenDay,
                    isGridFocused: isGridFocused,
                    showsKeys: mode == .week,
                    context: context,
                    actions: actions,
                    onChoose: { day in
                        chosenDayState = day
                        isGridFocused = true
                    },
                    onOpenDay: { day, adding in
                        chosenDayState = day
                        dayList = CalendarDayListRequest(day: day, adding: adding)
                    }
                )
            }
        }
        .frame(width: columnWidth * Double(CivilDay.week), alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                .strokeBorder(contrast == .increased ? Brand.borderStrong : Brand.workBorder, lineWidth: 1)
        )
        .focusable()
        .focused($isGridFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKey)
        .popover(
            item: $dayList,
            attachmentAnchor: .rect(
                .rect(
                    dayRect(
                        dayList?.day, weekStarts: weekStarts, rowHeights: rowHeights, columnWidth: columnWidth)))
        ) { request in
            CalendarDayList(
                day: request.day,
                entries: CalendarLayout.entries(on: request.day, in: entries),
                startsAdding: request.adding,
                context: context,
                actions: actions,
                onMoveItem: { item, days in
                    actions.change(item, CalendarLayout.moved(CalendarDates(item), by: days))
                    dayList?.day = request.day + days
                    chosenDayState = request.day + days
                },
                onClose: { dayList = nil }
            )
            .presentationDetents([.medium, .large])
        }
    }

    /// Where a day's cell is in the grid, for its list to point at.
    private func dayRect(_ day: Int?, weekStarts: [Int], rowHeights: [Double], columnWidth: Double) -> CGRect {
        guard let day,
            let week = weekStarts.firstIndex(where: { day >= $0 && day < $0 + CivilDay.week })
        else { return .zero }
        let top = weekdayHeaderHeight + rowHeights.prefix(week).reduce(0, +)
        return CGRect(
            x: Double(day - weekStarts[week]) * columnWidth, y: top, width: columnWidth, height: rowHeights[week])
    }

    // MARK: Keys

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        if press.modifiers.contains(.command) || press.modifiers.contains(.control)
            || press.modifiers.contains(.option)
        {
            return .ignored
        }
        switch press.key {
        case .leftArrow: return move(.previousDay)
        case .rightArrow: return move(.nextDay)
        case .upArrow: return move(.previousWeek)
        case .downArrow: return move(.nextWeek)
        case .home: return move(.weekStart)
        case .end: return move(.weekEnd)
        case .pageUp: return move(.previousPage)
        case .pageDown: return move(.nextPage)
        case .return:
            dayList = CalendarDayListRequest(day: chosenDay, adding: false)
            return .handled
        default:
            break
        }
        switch press.characters.lowercased() {
        case "n":
            dayList = CalendarDayListRequest(day: chosenDay, adding: true)
            return .handled
        case "t":
            chosenDayState = today
            return .handled
        default:
            return .ignored
        }
    }

    @discardableResult
    private func move(_ key: CalendarDayKey) -> KeyPress.Result {
        chosenDayState = CalendarLayout.day(
            after: key, from: chosenDay, firstWeekday: firstWeekday, mode: isPhone ? .month : mode)
        return .handled
    }

    // MARK: Undo

    private func announceChange(_ item: WorkItem, before: CalendarDates) {
        let name = viewModel.formattedKey(for: item, projects: model.projects) ?? item.title
        let itemID = item.id
        let next = ProjectsUndoNotice(
            message: ProjectsWords.timelineDatesChanged(name),
            undo: { undoChange(itemID, restore: before) })
        notice = next
        AccessibilityNotification.Announcement(String(localized: next.message)).post()
    }

    private func undoChange(_ itemID: Uuid, restore: CalendarDates) {
        notice = nil
        // The change is the newest thing on the system's stack: undoing it there keeps Redo, and Cmd+Z after it, right.
        if let undoManager, undoManager.canUndo {
            undoManager.undo()
            return
        }
        guard let item = model.workItemsByProject[projectID]?.first(where: { $0.id == itemID }) else { return }
        CalendarDateMover.change(item, to: restore, projectID: projectID, model: model, undoManager: nil)
    }

    // MARK: Actions

    private func makeActions(isContainer: @escaping (WorkItem) -> Bool) -> CalendarActions {
        let model = model
        let projectID = projectID
        let undoManager = undoManager
        let projects = model.projects
        let defaultStatus = statuses.first?.id
        let viewModel = viewModel
        let onInspect = onInspect
        let announce = announceChange
        return CalendarActions(
            inspect: onInspect,
            change: { item, dates in
                CalendarDateMover.change(
                    item, to: dates, projectID: projectID, model: model, undoManager: undoManager,
                    onChanged: announce)
            },
            copyID: { item in
                if let key = viewModel.formattedKey(for: item, projects: projects) {
                    CalendarPasteboard.copy(key)
                }
            },
            drop: { payload, day in
                guard
                    let item = model.workItemsByProject[projectID]?.first(where: { $0.id == payload.itemID })
                else { return false }
                let dates = CalendarLayout.dropped(CalendarDates(item), grabDay: payload.grabDay, dropDay: day)
                CalendarDateMover.change(
                    item, to: dates, projectID: projectID, model: model, undoManager: undoManager,
                    onChanged: announce)
                return true
            },
            create: { title, day in
                let stage = CalendarLayout.currentStage(
                    model.workItemsByProject[projectID] ?? [], isContainer: isContainer)
                let made = await model.createWorkItem(
                    title: title, projectID: projectID, statusID: defaultStatus, dueOn: CivilDay.key(day),
                    parentID: stage?.id)
                return made != nil
            }
        )
    }
}
