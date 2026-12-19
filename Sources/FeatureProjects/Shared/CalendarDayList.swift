import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Which day's list is open, and whether it opened to add an item. Its identity stays while the day moves, so the list
/// follows an item moved a day with ⌥← or ⌥→.
struct CalendarDayListRequest: Identifiable, Equatable {
    let id = UUID()
    var day: Int
    var adding: Bool
}

/// A day's list (D-406): what touches the day, what falls due on it first; a tap or Return opens an item, ↑ and ↓ walk the
/// list, ⌥← and ⌥→ move the chosen item a day; and a line that adds an item due on the day.
struct CalendarDayList: View {
    let day: Int
    let entries: [CalendarEntry]
    let startsAdding: Bool
    let context: CalendarContext
    let actions: CalendarActions
    let onMoveItem: (WorkItem, Int) -> Void
    let onClose: () -> Void

    private enum Field: Hashable {
        case list
        case add
    }

    @State private var newTitle = ""
    @State private var isSubmitting = false
    @State private var highlighted: Uuid?
    @FocusState private var focus: Field?

    private var initialFocus: Field? {
        if startsAdding && context.canEdit { return .add }
        return entries.isEmpty ? (context.canEdit ? .add : nil) : .list
    }

    private var highlightedEntry: CalendarEntry? {
        entries.first { $0.id == highlighted } ?? entries.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack(alignment: .firstTextBaseline) {
                Text(ProjectsWords.calendarDayList(context.format.long(day)))
                    .font(.headline)
                    .foregroundStyle(Brand.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.space2)
                #if os(iOS)
                Button(action: onClose) {
                    Text(SharedWords.done)
                }
                #endif
            }

            if entries.isEmpty {
                Text(ProjectsWords.calendarDayListEmpty)
                    .font(.subheadline)
                    .foregroundStyle(Brand.inkMuted)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.space0_5) {
                        ForEach(entries) { entry in
                            row(entry)
                        }
                    }
                }
                .frame(maxHeight: Size.sizeCalendarDayListMax)
                .focusable()
                .focused($focus, equals: .list)
                .focusEffectDisabled()
                .onKeyPress(phases: .down, action: handleKey)
            }

            if context.canEdit {
                TextField(
                    text: $newTitle,
                    prompt: Text(ProjectsWords.calendarAddPlaceholder(context.format.medium(day)))
                ) {
                    Text(ProjectsWords.calendarAddOn(context.format.medium(day)))
                }
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .add)
                .submitLabel(.done)
                .disabled(isSubmitting)
                .onSubmit(submit)
                #if os(macOS)
                if !entries.isEmpty {
                    Text(ProjectsWords.calendarDayListKeys)
                        .font(.caption)
                        .foregroundStyle(Brand.inkSubtle)
                }
                #endif
            }
        }
        .padding(Spacing.space3)
        #if os(macOS)
        .frame(width: Size.sizeCalendarDayList)
        #else
        .frame(minWidth: Size.sizeCalendarDayList, maxWidth: .infinity, alignment: .topLeading)
        #endif
        .defaultFocus($focus, initialFocus)
        .task {
            // Content of a popover takes focus only once it is on screen, so it is set here as well as by default.
            highlighted = entries.first?.id
            focus = initialFocus
        }
        .onChange(of: entries.map(\.id)) { _, ids in
            if let highlighted, ids.contains(highlighted) { return }
            highlighted = ids.first
        }
    }

    private func row(_ entry: CalendarEntry) -> some View {
        let item = entry.item
        let tone = context.tone(of: item)
        let late = context.daysLate(entry)
        let isHighlighted = focus == .list && highlightedEntry?.id == entry.id
        return Button {
            highlighted = entry.id
            actions.inspect(item)
        } label: {
            HStack(spacing: Spacing.space2) {
                Image(systemName: context.glyph(of: item))
                    .font(.caption)
                    .foregroundStyle(tone.dot)
                    .accessibilityHidden(true)
                if let key = context.keyFor(item) {
                    Text(verbatim: key)
                        .font(.caption.monospaced())
                        .foregroundStyle(Brand.inkSubtle)
                        .fixedSize()
                }
                Text(verbatim: item.title)
                    .font(.subheadline)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(2)
                Spacer(minLength: Spacing.space1)
                if late > 0 {
                    Text(ProjectsWords.daysOverdue(late))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.dangerText)
                        .fixedSize()
                }
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space1_5)
            .frame(maxWidth: .infinity, minHeight: Size.sizeRow, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Radius.radiusRow, style: .continuous)
                    .fill(isHighlighted ? Brand.workSelected : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .calendarPointerHover()
        .contextMenu {
            CalendarItemMenu(item: item, context: context, actions: actions)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: context.label(for: entry)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { actions.inspect(item) }
        .calendarMoveActions(item: item, context: context, actions: actions)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard let current = highlightedEntry,
            let index = entries.firstIndex(where: { $0.id == current.id })
        else { return .ignored }
        switch press.key {
        case .upArrow:
            highlighted = entries[max(0, index - 1)].id
            return .handled
        case .downArrow:
            highlighted = entries[min(entries.count - 1, index + 1)].id
            return .handled
        case .return:
            actions.inspect(current.item)
            return .handled
        case .leftArrow where press.modifiers.contains(.option) && context.canEdit:
            onMoveItem(current.item, -1)
            return .handled
        case .rightArrow where press.modifiers.contains(.option) && context.canEdit:
            onMoveItem(current.item, 1)
            return .handled
        default:
            return .ignored
        }
    }

    private func submit() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !isSubmitting else { return }
        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            if await actions.create(title, day) {
                newTitle = ""
                focus = .add
            }
        }
    }
}
