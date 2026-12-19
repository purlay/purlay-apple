import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A small sheet that sets an item's start and due days: the Timeline's way to move an item any distance without a drag
/// (A11Y-10, IPD-04). The pickers read and write the `YYYY-MM-DD` days in GMT, so a day is never shifted by a zone.
struct WorkItemDatesSheet: View {
    let item: WorkItem
    let itemKey: String?
    let onSave: (WorkItemDays) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hasStart: Bool
    @State private var start: Date
    @State private var hasDue: Bool
    @State private var due: Date

    private static let dayZone = TimeZone(secondsFromGMT: 0) ?? .gmt

    init(item: WorkItem, itemKey: String?, todayKey: String, onSave: @escaping (WorkItemDays) -> Void) {
        self.item = item
        self.itemKey = itemKey
        self.onSave = onSave
        let today = ProjectDateKey.date(from: todayKey) ?? .now
        _hasStart = State(initialValue: item.startsOn != nil)
        _start = State(initialValue: ProjectDateKey.date(from: item.startsOn) ?? today)
        _hasDue = State(initialValue: item.dueOn != nil)
        _due = State(initialValue: ProjectDateKey.date(from: item.dueOn) ?? today)
    }

    private var chosen: WorkItemDays {
        WorkItemDays(
            startsOn: hasStart ? ProjectDateKey.string(from: start, timeZone: Self.dayZone) : nil,
            dueOn: hasDue ? ProjectDateKey.string(from: due, timeZone: Self.dayZone) : nil)
    }

    private var isValid: Bool {
        WorkItemDateRange.isValid(startsOn: chosen.startsOn, dueOn: chosen.dueOn)
    }

    private var hasChanged: Bool {
        chosen != WorkItemDays(startsOn: item.startsOn, dueOn: item.dueOn)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $hasStart) {
                        Text(ProjectsWords.startDateLabel)
                    }
                    if hasStart {
                        DatePicker(selection: $start, displayedComponents: .date) {
                            Text(ProjectsWords.startDateLabel)
                        }
                    }
                    Toggle(isOn: $hasDue) {
                        Text(ProjectsWords.dueDateLabel)
                    }
                    if hasDue {
                        DatePicker(selection: $due, displayedComponents: .date) {
                            Text(ProjectsWords.dueDateLabel)
                        }
                    }
                } header: {
                    Text(verbatim: itemKey.map { "\($0) · \(item.title)" } ?? item.title)
                        .lineLimit(2)
                } footer: {
                    if !isValid {
                        Text(ProjectsWords.startAfterDue)
                            .foregroundStyle(Brand.dangerText)
                    }
                }
            }
            .environment(\.timeZone, Self.dayZone)
            .formStyle(.grouped)
            .navigationTitle(Text(ProjectsWords.timelineChangeDates))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    DiscardChangesCloseButton(
                        hasChanges: hasChanged, title: ProjectsWords.datesDiscardTitle,
                        message: ProjectsWords.datesDiscardMessage, onDiscard: { dismiss() })
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(chosen)
                        dismiss()
                    } label: {
                        Text(ProjectsWords.datesSave)
                    }
                    .disabled(!isValid || !hasChanged)
                }
            }
        }
        // A swipe down or a tap outside must not drop chosen dates without the same question (IPD-15's pattern).
        .interactiveDismissDisabled(hasChanged)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(minWidth: Size.sizeDialog, minHeight: 280)
        #endif
    }
}
