import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct RemindersView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let model: AppModel
    let onOpenMessage: (Uuid) -> Void

    @State private var rescheduling: MessageReminder?
    @State private var showingReschedule = false
    @State private var rescheduleDate = Date().addingTimeInterval(3_600)
    @State private var busyID: Uuid?
    @State private var errorText: String?

    var body: some View {
        Group {
            if model.remindersLoading && model.reminderItems.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.remindersFailed && model.reminderItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.remindersLoadFailed)
                    } icon: {
                        Image(systemName: "bell.slash")
                    }
                } actions: {
                    Button {
                        Task { await model.loadReminders() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                    .purlayButton(.primary)
                }
            } else if model.reminderItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noReminders)
                    } icon: {
                        Image(systemName: "bell.badge")
                    }
                } description: {
                    Text(Words.noRemindersDetail)
                }
            } else {
                List {
                    if let errorText {
                        Text(verbatim: errorText)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                            .listRowBackground(Color.clear)
                    }

                    ForEach(model.reminderItems, id: \.id) { reminder in
                        reminderRow(reminder)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    cancel(reminder)
                                } label: {
                                    Label {
                                        Text(Words.removeReminder)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                            }
                            .contextMenu {
                                Button {
                                    rescheduleDate = max(
                                        Date().addingTimeInterval(60), reminder.remindAt.date)
                                    rescheduling = reminder
                                    showingReschedule = true
                                } label: {
                                    Label {
                                        Text(Words.changeReminderTime)
                                    } icon: {
                                        Image(systemName: "clock")
                                    }
                                }
                                Button(role: .destructive) {
                                    cancel(reminder)
                                } label: {
                                    Label {
                                        Text(Words.removeReminder)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, Spacing.space2, for: .scrollContent)
                .refreshable { await model.loadReminders() }
            }
        }
        .purlayCanvas()
        .navigationTitle(Text(Words.reminders))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .task { await model.loadReminders() }
        .sheet(isPresented: $showingReschedule) {
            if let rescheduling {
                rescheduleSheet(rescheduling)
            }
        }
    }

    private func reminderRow(_ reminder: MessageReminder) -> some View {
        let sender = reminder.message.sender?.displayName ?? String(localized: Words.unknownSender)
        let channel = model.chat.channels[reminder.message.channelId]
        return Button {
            Task {
                await model.openMessage(reminder.message)
                onOpenMessage(reminder.message.channelId)
            }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                MessageMetaLine(sender: sender, channel: channel, date: reminder.message.createdAt.date)

                MessagePreview.text(reminder.message.content)
                    .font(.body)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(3)

                Label {
                    Text(verbatim: DayAndTime.text(reminder.remindAt.date))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "bell.fill")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Brand.accentText)
            }
            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
            .separatorFromRowLeadingEdge()
            .contentShape(Rectangle())
            .opacity(busyID == reminder.id ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .disabled(busyID == reminder.id)
    }

    private func rescheduleSheet(_ reminder: MessageReminder) -> some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(
                        selection: $rescheduleDate,
                        in: Date().addingTimeInterval(60)...,
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text(Words.scheduleWhen)
                    }
                }
                .listRowBackground(Brand.surface100)

                if let errorText {
                    Section {
                        Text(verbatim: errorText)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                    .listRowBackground(Brand.surface100)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.changeReminderTime))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) {
                        showingReschedule = false
                        rescheduling = nil
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            busyID = reminder.id
                            errorText = nil
                            defer { busyID = nil }
                            do {
                                try await model.setReminder(for: reminder.message, at: rescheduleDate)
                                showingReschedule = false
                                rescheduling = nil
                            } catch {
                                errorText = error.localizedDescription
                            }
                        }
                    } label: {
                        Text(SharedWords.done)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func cancel(_ reminder: MessageReminder) {
        Task {
            busyID = reminder.id
            errorText = nil
            defer { busyID = nil }
            do {
                try await model.cancelReminder(reminder)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
