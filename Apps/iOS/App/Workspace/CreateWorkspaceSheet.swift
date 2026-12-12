import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct CreateWorkspaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast

    let sessions: WorkspaceSessions
    @State private var name = ""
    @State private var slug = ""
    @State private var slugEdited = false
    @State private var busy = false
    @State private var failed = false

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var resolvedSlug: String {
        let raw = slugEdited ? slug : Self.slugify(name)
        return Self.slugify(raw)
    }
    private var valid: Bool { !cleanName.isEmpty && !resolvedSlug.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $name) {
                        Text(Words.workspaceName)
                    }
                    .onChange(of: name) { _, next in
                        failed = false
                        if !slugEdited { slug = Self.slugify(next) }
                    }

                    TextField(text: $slug) {
                        Text(Words.workspaceSlug)
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: slug) { _, next in
                        if next != Self.slugify(name) { slugEdited = true }
                        if next.isEmpty { slugEdited = false }
                    }

                    if !resolvedSlug.isEmpty {
                        Text(verbatim: "purlay.app/w/\(resolvedSlug)")
                            .font(.caption.monospaced())
                            .foregroundStyle(Brand.subtleInk(contrast))
                    }
                }
                .listRowBackground(Brand.surface100)

                if failed {
                    Section {
                        Text(EngineWords.tryAgain)
                            .foregroundStyle(Brand.dangerText)
                    }
                    .listRowBackground(Brand.surface100)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(Words.createWorkspace))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await submit() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(Words.create)
                        }
                    }
                    .disabled(!valid || busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func submit() async {
        guard valid, !busy else { return }
        #if DEBUG && targetEnvironment(simulator)
        if DemoEnvironment.isEnabled {
            busy = true
            defer { busy = false }
            guard let created = await DemoEnvironment.createWorkspace(name: cleanName, slug: resolvedSlug) else {
                failed = true
                return
            }
            await RootActions.refreshAccount(sessions.active)
            await sessions.select(created.id)
            dismiss()
            return
        }
        #endif

        if let web = sessions.active.webFrontDoor {
            openURL(web)
            dismiss()
        }
    }

    /// The longest address a workspace may have.
    private static let maxSlugLength = 40

    /// The address a name gives, folded as a channel's name is: accents are dropped and not the letters under them, so
    /// "Çağ Üretim" is "cag-uretim".
    static func slugify(_ raw: String) -> String {
        var slug = String(ChannelName.typed(raw).prefix(maxSlugLength))
        while slug.hasSuffix("-") { slug.removeLast() }
        return slug
    }
}
