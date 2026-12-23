import FeatureChat
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct ScheduledMessagesView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let model: AppModel
    let onOpenChannel: (Uuid) -> Void

    @State private var editing: ScheduledMessage?
    @State private var showingEditSheet = false
    @State private var busyID: Uuid?
    @State private var errorText: String?

    var body: some View {
        Group {
            if model.scheduledLoading && model.scheduledItems.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.scheduledFailed && model.scheduledItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.scheduledLoadFailed)
                    } icon: {
                        Image(systemName: "clock.badge.exclamationmark")
                    }
                } actions: {
                    Button {
                        Task { await model.loadScheduled() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                    .purlayButton(.primary)
                }
            } else if model.scheduledItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noScheduledMessages)
                    } icon: {
                        Image(systemName: "clock")
                    }
                } description: {
                    Text(Words.noScheduledMessagesDetail)
                }
            } else {
                List {
                    if let errorText {
                        Text(verbatim: errorText)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                            .listRowBackground(Color.clear)
                    }

                    ForEach(model.scheduledItems, id: \.id) { scheduled in
                        scheduledRow(scheduled)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    cancel(scheduled)
                                } label: {
                                    Label {
                                        Text(Words.cancelScheduled)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                                Button {
                                    sendNow(scheduled)
                                } label: {
                                    Label {
                                        Text(Words.sendNow)
                                    } icon: {
                                        Image(systemName: "paperplane")
                                    }
                                }
                                .tint(Brand.accent)
                            }
                            .contextMenu {
                                Button {
                                    sendNow(scheduled)
                                } label: {
                                    Label {
                                        Text(Words.sendNow)
                                    } icon: {
                                        Image(systemName: "paperplane")
                                    }
                                }
                                Button {
                                    editing = scheduled
                                    showingEditSheet = true
                                } label: {
                                    Label {
                                        Text(Words.editMessage)
                                    } icon: {
                                        Image(systemName: "pencil")
                                    }
                                }
                                Divider()
                                Button(role: .destructive) {
                                    cancel(scheduled)
                                } label: {
                                    Label {
                                        Text(Words.cancelScheduled)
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
                .refreshable { await model.refreshScheduled(isEditing: { showingEditSheet }) }
            }
        }
        .purlayCanvas()
        .navigationTitle(Text(Words.scheduledMessages))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .task { await model.refreshScheduled(isEditing: { showingEditSheet }) }
        .sheet(isPresented: $showingEditSheet) {
            if let editing {
                ScheduleMessageSheet(
                    model: model,
                    channel: editing.channelId,
                    parent: editing.parentId,
                    text: editing.content,
                    existing: editing,
                    words: Words.chatStrings
                )
            }
        }
    }

    private func scheduledRow(_ scheduled: ScheduledMessage) -> some View {
        let channel = model.chat.channels[scheduled.channelId]
        let channelName =
            channel.map {
                $0.type == .directMessage ? $0.title : "#\($0.title)"
            } ?? String(localized: Words.channelUnavailable)

        return Button {
            onOpenChannel(scheduled.channelId)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                HStack(spacing: Spacing.space2) {
                    Text(verbatim: channelName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    if scheduled.parentId != nil {
                        PurlayStatusPill(Text(SharedWords.reply), tone: .neutral, showDot: false)
                    }
                    Spacer(minLength: 0)
                }

                MessagePreview.text(
                    scheduled.content.isEmpty ? String(localized: Words.attachmentMessage) : scheduled.content
                )
                .font(.body)
                .foregroundStyle(Brand.quietInk(contrast))
                .lineLimit(3)

                Label {
                    Text(verbatim: DayAndTime.text(scheduled.sendAt.date))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: scheduled.state == .failed ? "exclamationmark.triangle.fill" : "clock")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(scheduled.state == .failed ? Brand.dangerText : Brand.accentText)

                if scheduled.state == .failed, let refusal = SharedWords.scheduledRefusal(scheduled.failureCode) {
                    Text(refusal)
                        .font(.caption)
                        .foregroundStyle(Brand.dangerText)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
            .separatorFromRowLeadingEdge()
            .contentShape(Rectangle())
            .opacity(busyID == scheduled.id ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .disabled(busyID == scheduled.id)
    }

    /// A refusal about the words or the person is said in the app's own language.
    private static func words(for error: any Error) -> String {
        SharedWords.sendRefusal(error as? SchedulingFailure).map { String(localized: $0) } ?? error.localizedDescription
    }

    private func sendNow(_ scheduled: ScheduledMessage) {
        Task {
            busyID = scheduled.id
            errorText = nil
            defer { busyID = nil }
            do {
                try await model.sendScheduledNow(scheduled)
            } catch {
                errorText = Self.words(for: error)
            }
        }
    }

    private func cancel(_ scheduled: ScheduledMessage) {
        Task {
            busyID = scheduled.id
            errorText = nil
            defer { busyID = nil }
            do {
                try await model.cancelScheduled(scheduled)
            } catch {
                errorText = Self.words(for: error)
            }
        }
    }
}
