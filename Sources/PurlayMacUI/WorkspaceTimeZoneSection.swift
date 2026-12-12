#if os(macOS)
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// Allows workspace owners and administrators to configure the workspace time zone used by Projects dashboards and dates.
struct WorkspaceTimeZoneSection: View {
    let model: AppModel
    @State private var selectedZone = ""
    @State private var saving = false
    @State private var saved = false

    private static let knownZones = TimeZone.knownTimeZoneIdentifiers.sorted()

    private var canEdit: Bool {
        model.workspaceRole == .owner || model.workspaceRole == .admin
    }

    private var zones: [String] {
        guard !selectedZone.isEmpty, !Self.knownZones.contains(selectedZone) else { return Self.knownZones }
        return [selectedZone] + Self.knownZones
    }

    var body: some View {
        Section {
            if canEdit {
                Picker("Workspace time zone", selection: $selectedZone) {
                    ForEach(zones, id: \.self) { zone in
                        Text(zone).tag(zone)
                    }
                }
                .disabled(saving)

                HStack(spacing: Spacing.space3) {
                    Button("Use This Mac’s Time Zone") {
                        apply(TimeZone.current.identifier)
                    }
                    .disabled(saving || selectedZone == TimeZone.current.identifier)

                    Spacer()

                    if saving {
                        ProgressView().controlSize(.small)
                    } else if saved {
                        Label("Changes Saved", systemImage: "checkmark")
                            .font(.caption)
                            .foregroundStyle(Colors.successText.style)
                    }
                }
            } else {
                LabeledContent("Workspace time zone", value: model.workspaceTimeZone)
            }
            Text("Used for project due dates, daily summaries, and dashboard windows.")
                .font(.caption)
                .foregroundStyle(Brand.inkMuted)
        } header: {
            Text("Time Zone")
        }
        .onAppear {
            selectedZone = model.workspaceTimeZone
        }
        .onChange(of: model.workspaceTimeZone) { _, newValue in
            if !saving { selectedZone = newValue }
        }
        .onChange(of: selectedZone) { old, newValue in
            guard !old.isEmpty, newValue != old, newValue != model.workspaceTimeZone else { return }
            apply(newValue)
        }
    }

    private func apply(_ zone: String) {
        selectedZone = zone
        saved = false
        saving = true
        Task {
            let ok = await model.setWorkspaceTimeZone(zone)
            saving = false
            saved = ok
        }
    }
}
#endif
