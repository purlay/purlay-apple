import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// The quiet bar that says Deep Work is on, until when, with End (`UX.md` §8: a mode you can forget you are in is a mode that loses you
/// messages). The mention badges are not drawn while it lasts; the counts are kept, so they are all there when it ends.
struct DeepWorkBar: View {
    let model: AppModel

    var body: some View {
        if let end = model.deepWorkEnds {
            // The minutes are asked when drawn, and drawn again each half minute and at the end itself. The model compares the end
            // to the clock but nothing it observes changes when that moment passes, so the timeline is what takes the bar away.
            TimelineView(DeepWorkBarSchedule(end: end)) { context in
                if context.date < end, model.deepWorkEnds != nil {
                    HStack(spacing: Spacing.space2) {
                        Image(systemName: "moon.fill").foregroundStyle(Brand.accentText)
                        Text("Deep Work until \(end, style: .time)")
                        Text("·").foregroundStyle(Brand.inkMuted)
                        Text("\(model.deepWorkMinutesLeft) min left").foregroundStyle(Brand.inkMuted)
                        Spacer()
                        Button("End") { Task { await model.endDeepWork() } }
                            .purlayActionButton(.secondary, compact: true)
                    }
                    .font(.callout)
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space1 + Stroke.strokeFocus)
                    .background(Brand.surface050)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Brand.borderSubtle)
                            .frame(height: Stroke.strokeHairline)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Every half minute from now, and then the end itself, so the bar goes at the instant Deep Work does.
struct DeepWorkBarSchedule: TimelineSchedule {
    static let step: TimeInterval = 30
    let end: Date

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> UnfoldFirstSequence<Date> {
        sequence(first: startDate) { last in last >= end ? nil : min(last.addingTimeInterval(Self.step), end) }
    }
}

/// The whiles Deep Work can be started for, each named once for every menu that offers them.
extension DeepWork.Length {
    var title: LocalizedStringKey {
        switch self {
        case .halfHour: "Deep Work for 30 Minutes"
        case .hour: "Deep Work for an Hour"
        case .twoHours: "Deep Work for 2 Hours"
        case .untilTomorrow: "Deep Work Until Tomorrow"
        }
    }
}

/// What the person can do about Deep Work, as menu items: off, each while to start it for; on, the end and what is left. The
/// menu bar's carry ⇧⌘D on the item the shortcut does (an hour, or the end), so no item is offered twice. Nothing is offered
/// to a window that is not signed in.
public struct DeepWorkItems: View {
    let model: AppModel
    let showsShortcut: Bool

    public init(model: AppModel, showsShortcut: Bool = false) {
        self.model = model
        self.showsShortcut = showsShortcut
    }

    public var body: some View {
        if model.deepWorkEnds != nil {
            Button("End Deep Work (\(model.deepWorkMinutesLeft) min left)") { Task { await model.endDeepWork() } }
                .keyboardShortcut(showsShortcut ? DeepWorkShortcut.key : nil)
                .disabled(model.phase != .ready)
        } else {
            ForEach(DeepWork.Length.allCases, id: \.self) { length in
                Button(length.title) { Task { await model.startDeepWork(length) } }
                    .keyboardShortcut(showsShortcut && length == DeepWork.shortcut ? DeepWorkShortcut.key : nil)
                    .disabled(model.phase != .ready)
            }
        }
    }
}

/// The same choices in the app's own dropdowns (the toolbar's and the account menu's), each closing the dropdown it is in.
struct DeepWorkDropdownItems: View {
    let model: AppModel
    let dismiss: () -> Void

    var body: some View {
        if model.deepWorkEnds != nil {
            PurlayDropdownItem(systemImage: "moon.zzz") {
                Task { await model.endDeepWork() }
                dismiss()
            } label: {
                Text("End Deep Work (\(model.deepWorkMinutesLeft) min left)")
            }
        } else {
            ForEach(DeepWork.Length.allCases, id: \.self) { length in
                PurlayDropdownItem(systemImage: "moon") {
                    Task { await model.startDeepWork(length) }
                    dismiss()
                } label: {
                    Text(length.title)
                }
            }
        }
    }
}

/// ⇧⌘D: Deep Work for an hour, or its end.
enum DeepWorkShortcut {
    static let key = KeyboardShortcut("d", modifiers: [.command, .shift])
}
