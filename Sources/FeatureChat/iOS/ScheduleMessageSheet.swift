import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

public struct ScheduleMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    private let model: AppModel
    private let channel: Uuid
    private let parent: Uuid?
    private let existing: ScheduledMessage?
    private let words: ChatStrings
    private let completed: () -> Void

    @State private var id = Uuid(UUID())
    @State private var text: String
    @State private var date: Date
    @State private var files: [Attachment]
    @State private var busy = false
    @State private var errorText: String?

    public init(
        model: AppModel,
        channel: Uuid,
        parent: Uuid?,
        text: String,
        existing: ScheduledMessage? = nil,
        words: ChatStrings,
        completed: @escaping () -> Void = {}
    ) {
        self.model = model
        self.channel = channel
        self.parent = parent
        self.existing = existing
        self.words = words
        self.completed = completed
        _text = State(initialValue: text)
        _date = State(
            initialValue: existing.map {
                $0.sendAt.date > Date().addingTimeInterval(60) ? $0.sendAt.date : Date().addingTimeInterval(3_600)
            } ?? Date().addingTimeInterval(3_600))
        _files = State(
            initialValue: existing?.attachments
                ?? model.uploads(channel: channel, parent: parent).compactMap(\.attachment))
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    if existing != nil {
                        TextField(text: $text, axis: .vertical) {
                            Text(words.writeMessage)
                        }
                        .lineLimit(2...8)
                    } else {
                        Text(
                            verbatim: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? String(localized: words.attachmentMessage)
                                : text
                        )
                        .lineLimit(5)
                        .foregroundStyle(Brand.quietInk(contrast))
                    }

                    if !files.isEmpty {
                        ForEach(files, id: \.id) { file in
                            HStack {
                                Label {
                                    Text(verbatim: file.fileName)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                } icon: {
                                    Image(systemName: "paperclip")
                                }
                                .font(.caption)
                                if existing != nil {
                                    Spacer()
                                    Button {
                                        files.removeAll { $0.id == file.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(Brand.subtleInk(contrast))
                                            .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .purlayPointerHover()
                                    .accessibilityLabel(Text(words.removeAttachment))
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Brand.surface100)

                Section {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.space2) {
                            inOneHourButton
                            tomorrowMorningButton
                        }
                        VStack(alignment: .leading, spacing: Spacing.space2) {
                            inOneHourButton
                            tomorrowMorningButton
                        }
                    }

                    DatePicker(
                        selection: $date,
                        in: Date().addingTimeInterval(60)...,
                        displayedComponents: [.date, .hourAndMinute]
                    ) {
                        Text(words.scheduleWhen)
                    }
                } footer: {
                    Text(words.scheduleHint)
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
            .navigationTitle(Text(words.scheduleMessage))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                        .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(existing == nil ? words.schedule : words.saveChanges)
                        }
                    }
                    .disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private var inOneHourButton: some View {
        Button {
            date = Date().addingTimeInterval(3_600)
        } label: {
            Text(words.inOneHour)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, Spacing.space3)
                .padding(.vertical, Spacing.space1_5)
                .background(Brand.accentSubtle, in: Capsule())
                .foregroundStyle(Brand.accentText)
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
    }

    private var tomorrowMorningButton: some View {
        Button {
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
            date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        } label: {
            Text(words.tomorrowMorning)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, Spacing.space3)
                .padding(.vertical, Spacing.space1_5)
                .background(Brand.accentSubtle, in: Capsule())
                .foregroundStyle(Brand.accentText)
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
    }

    private func save() async {
        busy = true
        errorText = nil
        defer { busy = false }
        do {
            if let existing {
                try await model.updateScheduled(existing, text: text, files: files, at: date)
            } else {
                try await model.scheduleDraft(id: id, text: text, channel: channel, parent: parent, at: date)
            }
            completed()
            dismiss()
        } catch {
            errorText =
                SharedWords.sendRefusal(error as? SchedulingFailure).map { String(localized: $0) }
                ?? error.localizedDescription
        }
    }
}
