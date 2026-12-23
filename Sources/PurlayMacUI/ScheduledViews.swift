#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

enum TimingActionFeedback: Equatable, View {
    case schedulingUnavailable
    case remindersUnavailable
    case failure(String)

    init(_ error: any Error) {
        if let refusal = SharedWords.sendRefusal(error as? SchedulingFailure) {
            self = .failure(String(localized: refusal))
            return
        }
        switch (error as? SchedulingFailure, error as? ReminderFailure) {
        case (.temporarilyUnavailable, _): self = .schedulingUnavailable
        case (_, .temporarilyUnavailable): self = .remindersUnavailable
        default: self = .failure(error.localizedDescription)
        }
    }

    var body: some View {
        switch self {
        case .schedulingUnavailable:
            InlineInformation(text: "Scheduled messages are temporarily unavailable. Try again.", dismiss: nil)
        case .remindersUnavailable:
            InlineInformation(text: "Message reminders are temporarily unavailable. Try again.", dismiss: nil)
        case .failure(let message):
            Text(message).font(.callout).foregroundStyle(Colors.dangerText.style)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FutureTimePicker: View {
    @Binding var date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: Spacing.space2) {
                Button("In one hour") { date = Date.now.addingTimeInterval(3_600) }
                    .purlayActionButton(.secondary, compact: true)
                Button("Tomorrow at 9 AM") {
                    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
                    date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                }
                .purlayActionButton(.secondary, compact: true)
            }
            // The server refuses a time less than a minute away, so the picker does not offer one.
            DatePicker(
                "When", selection: $date, in: Date.now.addingTimeInterval(60)...,
                displayedComponents: [.date, .hourAndMinute])
            Text("Time zone: \(TimeZone.current.identifier)")
                .font(.caption).foregroundStyle(Brand.inkMuted)
        }
    }
}

struct ScheduleMessageSheet: View {
    let model: AppModel
    let channel: Uuid
    let parent: Uuid?
    let existing: ScheduledMessage?
    let completed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var id = Uuid(UUID())
    @State private var text: String
    @State private var date: Date
    @State private var files: [Attachment]
    @State private var busy = false
    @State private var feedback: TimingActionFeedback?

    init(
        model: AppModel, channel: Uuid, parent: Uuid?, text: String, existing: ScheduledMessage? = nil,
        completed: @escaping () -> Void = {}
    ) {
        self.model = model
        self.channel = channel
        self.parent = parent
        self.existing = existing
        self.completed = completed
        _text = State(initialValue: text)
        _date = State(
            initialValue: existing.map {
                $0.sendAt.date > .now.addingTimeInterval(60) ? $0.sendAt.date : .now.addingTimeInterval(3_600)
            } ?? .now.addingTimeInterval(3_600))
        _files = State(
            initialValue: existing?.attachments
                ?? model.uploads(channel: channel, parent: parent).compactMap(\.attachment))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(existing == nil ? "Schedule Message" : "Edit Scheduled Message").font(.title2.bold())
            Text(model.chat.channels[channel].map(Words.channelLabel) ?? "Conversation").foregroundStyle(Brand.inkMuted)
            if existing != nil {
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(Spacing.space2)
                    .frame(minHeight: 100, maxHeight: 160)
                    .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusMd))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusMd)
                            .strokeBorder(Brand.borderDefault, lineWidth: Stroke.strokeHairline)
                    }
                    .accessibilityLabel("Message")
            } else {
                MessageSummary(content: text).lineLimit(5)
            }
            if !files.isEmpty {
                ForEach(files, id: \.id) { file in
                    HStack {
                        Label(file.fileName, systemImage: "paperclip").lineLimit(1)
                        if existing != nil {
                            Spacer()
                            Button {
                                files.removeAll { $0.id == file.id }
                            } label: {
                                Label {
                                    Text(SharedWords.remove)
                                } icon: {
                                    Image(systemName: "xmark")
                                }
                            }
                            .labelStyle(.iconOnly)
                            .purlayActionButton(.ghost, compact: true, shape: .circle)
                        }
                    }.font(.caption)
                }
            }
            FutureTimePicker(date: $date)
            Text("Sends even when Purlay is closed. You can edit or cancel it in Scheduled.")
                .font(.caption).foregroundStyle(Brand.inkMuted)
            if let feedback { feedback }
            HStack(spacing: Spacing.space2) {
                Button {
                    dismiss()
                } label: {
                    Text(SharedWords.cancel)
                }
                .keyboardShortcut(.cancelAction)
                .purlayActionButton(.secondary)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button(existing == nil ? "Schedule" : "Save Changes") { Task { await save() } }
                    .keyboardShortcut(.defaultAction)
                    .purlayActionButton(.primary)
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(Brand.surface100)
        .disabled(busy)
        .interactiveDismissDisabled(busy)
    }

    private func save() async {
        busy = true
        feedback = nil
        defer { busy = false }
        do {
            if let existing {
                try await model.updateScheduled(existing, text: text, files: files, at: date)
            } else {
                try await model.scheduleDraft(id: id, text: text, channel: channel, parent: parent, at: date)
            }
            completed()
            dismiss()
        } catch { feedback = TimingActionFeedback(error) }
    }
}

struct ScheduledSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPage) private var isPage
    @State private var editing: ScheduledMessage?
    @State private var cancelling: ScheduledMessage?
    @State private var busy: Uuid?
    @State private var feedback: TimingActionFeedback?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                title: "Scheduled Messages", subtitle: "Messages waiting for their time to be sent.", image: "clock",
                refresh: { Task { await refresh() } }, refreshing: model.scheduledLoading
            ) { dismiss() }
            Divider()
            if let feedback { feedback.padding(.horizontal) }
            if model.scheduledFailed, !model.scheduledItems.isEmpty {
                HStack {
                    Text("Scheduled messages could not be refreshed.")
                    Button("Retry") { Task { await refresh() } }
                }.padding()
            }
            if model.scheduledItems.isEmpty {
                if model.scheduledLoading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.scheduledFailed {
                    ContentUnavailableView {
                        Label("Could Not Load Scheduled Messages", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Check your connection and try again.")
                    } actions: {
                        Button {
                            Task { await model.loadScheduled() }
                        } label: {
                            Text(EngineWords.tryAgain)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        "No Scheduled Messages", systemImage: "clock",
                        description: Text("Choose Schedule beside Send in a conversation.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                List(model.scheduledItems, id: \.id) { message in
                    ScheduledRow(
                        model: model,
                        message: message,
                        busy: busy == message.id,
                        sendNow: { sendNow(message) },
                        edit: { editing = message },
                        cancel: { cancelling = message }
                    )
                    .frame(maxWidth: isPage ? 880 : .infinity)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Brand.surface100)
        .modifier(ModalFrame(width: 600, height: 500))
        .task {
            await refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard !Task.isCancelled else { return }
                await refresh()
            }
        }
        .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let editing {
                ScheduleMessageSheet(
                    model: model, channel: editing.channelId, parent: editing.parentId, text: editing.content,
                    existing: editing)
            }
        }
        .confirmationDialog(
            "Cancel this scheduled message?",
            isPresented: Binding(get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }),
            presenting: cancelling
        ) { message in
            Button("Cancel Scheduled Message", role: .destructive) {
                Task {
                    busy = message.id
                    feedback = nil
                    defer { busy = nil }
                    do { try await model.cancelScheduled(message) } catch { feedback = TimingActionFeedback(error) }
                }
            }
        } message: { _ in
            Text("It will not be sent. This cannot be undone.")
        }
    }

    private func refresh() async {
        await model.refreshScheduled(isEditing: { editing != nil })
    }

    private func sendNow(_ message: ScheduledMessage) {
        Task {
            busy = message.id
            feedback = nil
            defer { busy = nil }
            do { try await model.sendScheduledNow(message) } catch { feedback = TimingActionFeedback(error) }
        }
    }
}

private struct ScheduledRow: View {
    let model: AppModel
    let message: ScheduledMessage
    let busy: Bool
    let sendNow: () -> Void
    let edit: () -> Void
    let cancel: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.chat.channels[message.channelId].map(Words.channelLabel) ?? "Conversation")
                    .font(.headline)
                    .foregroundStyle(Brand.ink)
                if message.parentId != nil {
                    Label {
                        Text(SharedWords.reply)
                    } icon: {
                        Image(systemName: "arrowshape.turn.up.left")
                    }
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
                }
                Spacer()
                Menu {
                    Button(action: sendNow) {
                        Label {
                            Text(SharedWords.sendNow)
                        } icon: {
                            Image(systemName: "paperplane")
                        }
                    }
                    Button("Edit…", action: edit)
                    Button("Cancel Scheduled Message…", role: .destructive, action: cancel)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .rowActionsMenu()
                .accessibilityLabel("Scheduled message actions")
                .disabled(busy)
            }
            MessageSummary(content: message.content)
                .foregroundStyle(Brand.ink)
                .lineLimit(3)
            if !message.attachments.isEmpty {
                Label("\(message.attachments.count) attachments", systemImage: "paperclip")
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
            }
            if message.state == .failed, let refusal = SharedWords.scheduledRefusal(message.failureCode) {
                Label {
                    Text(refusal)
                } icon: {
                    Image(systemName: "hand.raised")
                }
                .font(.caption).foregroundStyle(Brand.dangerText)
            } else if message.state == .failed,
                message.failureCode.map(ErrorCode.init(rawValue:)) == .onlyAdminsPost
            {
                Label(
                    "Only owners and admins post in this channel. You can still reply in a thread.",
                    systemImage: "megaphone"
                )
                .font(.caption).foregroundStyle(Brand.dangerText)
            } else if message.state == .failed {
                Label(
                    "Could not send. Check access and attachments, then edit to try again.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption).foregroundStyle(Brand.dangerText)
            } else {
                Label(
                    DateText.moment(message.sendAt.date),
                    systemImage: "clock"
                )
                .font(.caption).foregroundStyle(Brand.inkMuted)
            }
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, 6)
        .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}
#endif
