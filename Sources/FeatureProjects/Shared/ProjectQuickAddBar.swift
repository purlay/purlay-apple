import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Inline quick-add field for creating a work item directly inside a list or project view.
struct ProjectQuickAddBar: View {
    @Binding var text: String
    let isSubmitting: Bool
    let onSubmit: () -> Void

    @FocusState private var isFocused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        !trimmedText.isEmpty && trimmedText.count <= 200 && !isSubmitting
    }

    private var controlMinHeight: Double {
        #if os(macOS)
        return 38
        #else
        return Size.sizeControlTouch
        #endif
    }

    var body: some View {
        HStack(spacing: Spacing.space2) {
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(Brand.accentText)
                .accessibilityHidden(true)

            TextField("", text: $text, prompt: Text(ProjectsWords.quickAddPlaceholder))
                .textFieldStyle(.plain)
                .purlayFont(Typography.row, weight: .regular)
                .foregroundStyle(Brand.ink)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(submitIfValid)
                #if os(macOS)
            .onExitCommand {
                isFocused = false
                PurlayFocus.clear()
            }
                #endif

            if !trimmedText.isEmpty {
                Text("\(trimmedText.count)/200")
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(trimmedText.count >= 180 ? Brand.dangerText : Brand.inkSubtle)
            }

            if isSubmitting {
                ProgressView()
                    .controlSize(.small)
            } else if !trimmedText.isEmpty {
                Button {
                    submitIfValid()
                } label: {
                    Label {
                        Text(ProjectsWords.createItem)
                    } icon: {
                        Image(systemName: "arrow.up")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.primary, compact: true, shape: .circle)
                .disabled(!canSubmit)
            }
        }
        .padding(.horizontal, Spacing.space3)
        .frame(minHeight: controlMinHeight)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    isFocused
                        ? Brand.composerFocus
                        : (contrast == .increased ? Brand.borderStrong : Brand.workBorder),
                    lineWidth: isFocused ? 1.5 : Stroke.strokeHairline
                )
        }
        .contentShape(.rect(cornerRadius: Radius.radiusCard))
        .onTapGesture {
            isFocused = true
        }
        .purlayTokenShadow(Shadows.shadowWorkCard, intensity: 0.14)
    }

    private func submitIfValid() {
        guard canSubmit else { return }
        onSubmit()
    }
}
