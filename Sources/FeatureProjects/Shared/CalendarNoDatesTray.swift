import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The No dates tray: the items with neither a start nor a due day. On a Mac or an iPad one is dragged onto a day to be due
/// on it (D-406).
struct CalendarNoDatesTray: View {
    let items: [WorkItem]
    let context: CalendarContext
    let actions: CalendarActions
    let maxHeight: Double?

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            Text(ProjectsWords.calendarNoDates)
                .font(.headline)
                .foregroundStyle(Brand.ink)
                .accessibilityAddTraits(.isHeader)
            Text(context.canEdit ? ProjectsWords.calendarNoDatesHint : ProjectsWords.calendarNoDatesHintRead)
                .font(.caption)
                .foregroundStyle(Brand.quietInk(contrast))
                .fixedSize(horizontal: false, vertical: true)

            if items.isEmpty {
                Text(ProjectsWords.calendarNoDatesEmpty)
                    .font(.subheadline)
                    .foregroundStyle(Brand.inkMuted)
            } else if let maxHeight {
                ScrollView {
                    rows
                }
                .frame(maxHeight: maxHeight)
            } else {
                rows
            }
        }
        .padding(Spacing.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.workSurface, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                .strokeBorder(contrast == .increased ? Brand.borderStrong : Brand.workBorder, lineWidth: 1)
        )
    }

    private var rows: some View {
        LazyVStack(alignment: .leading, spacing: Spacing.space0_5) {
            ForEach(items, id: \.id) { item in
                row(item)
            }
        }
    }

    @ViewBuilder
    private func row(_ item: WorkItem) -> some View {
        let tone = context.tone(of: item)
        let base = Button {
            actions.inspect(item)
        } label: {
            HStack(spacing: Spacing.space2) {
                Circle()
                    .fill(tone.dot)
                    .frame(width: Spacing.space1_5, height: Spacing.space1_5)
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
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space1_5)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .calendarPointerHover()
        .contextMenu {
            CalendarItemMenu(item: item, context: context, actions: actions)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: rowLabel(item)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { actions.inspect(item) }
        .accessibilityActions {
            if context.mayChange {
                Button {
                    actions.change(item, CalendarLayout.placed(WorkItemDays(item), on: context.today))
                } label: {
                    Text(ProjectsWords.calendarMoveToToday)
                }
            }
        }

        if context.canEdit {
            base.draggable(CalendarDragPayload(itemID: item.id, grabDay: nil).encoded) {
                CalendarDragPreview(title: item.title, tone: tone)
            }
        } else {
            base
        }
    }

    private func rowLabel(_ item: WorkItem) -> String {
        [context.keyFor(item), item.title].compactMap { $0 }.joined(separator: " ")
    }

    private var rowHeight: Double {
        #if os(iOS)
        return Size.sizeControlTouch
        #else
        return Size.sizeRow
        #endif
    }
}
