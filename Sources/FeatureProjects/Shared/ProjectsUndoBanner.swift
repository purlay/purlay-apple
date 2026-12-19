import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// A short word after a change of days or a copy, with the way back when there is one. The project page shows it at the
/// foot of the screen, so it is in sight wherever the Timeline or the Calendar has been scrolled to (IPD-09).
struct ProjectsUndoNotice: Identifiable {
    let id = UUID()
    let message: LocalizedStringResource
    let undo: (@MainActor () -> Void)?
}

/// The one rule for a shown notice's way out, whether its Undo, its dismiss or its time running out ends it. A notice is
/// taken away with the first of them, so its Undo can run once, and an act that arrives after it has gone (a tap as it
/// expires, an Undo of a notice already replaced) does nothing.
enum ProjectsUndoNoticeRule {
    /// Takes the notice away and returns its Undo, when `id` is the notice shown and it has one.
    @MainActor
    static func use(_ notice: inout ProjectsUndoNotice?, id: UUID) -> (@MainActor () -> Void)? {
        guard let current = notice, current.id == id else { return nil }
        notice = nil
        return current.undo
    }

    /// Takes the notice away when `id` is the notice shown; a timer or a dismiss for an older notice leaves the new one.
    static func end(_ notice: inout ProjectsUndoNotice?, id: UUID) {
        guard notice?.id == id else { return }
        notice = nil
    }
}

/// The short word after a change of days, with Undo when there is a way back: the Timeline's and the Calendar's (IPD-09).
/// It is a surface of its own: a tap anywhere on it is its tap, never the row underneath, and while the pointer or a finger
/// is on it the word stays, so it is never taken away under a tap (the clock starts again when it lets go).
struct ProjectsUndoBanner: View {
    let message: LocalizedStringResource
    /// Nil for a word with nothing to undo (a copied ID).
    let onUndo: (() -> Void)?
    let onDismiss: () -> Void
    let onHoldChange: (Bool) -> Void

    @GestureState private var isTouching = false

    var body: some View {
        HStack(spacing: Spacing.space3) {
            Text(message)
                .font(.callout)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onUndo {
                Button(action: onUndo) {
                    Text(ProjectsWords.timelineUndo)
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel(Text(EngineWords.dismiss))
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: Size.sizeToastWide)
        .purlaySurface(.notice, in: .rect(cornerRadius: Radius.radius3))
        .contentShape(.rect(cornerRadius: Radius.radius3))
        .onHover(perform: onHoldChange)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isTouching) { _, state, _ in state = true }
        )
        .onChange(of: isTouching) { _, touching in onHoldChange(touching) }
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// The page's undo word at its foot: one notice at a time. It goes when its Undo is used, when it is dismissed, or when
    /// its time is up (`duration`, counted from the last moment the pointer or a finger was not on it).
    func projectsUndoNotice(_ notice: Binding<ProjectsUndoNotice?>, duration: Duration = .seconds(6)) -> some View {
        modifier(ProjectsUndoNoticeModifier(notice: notice, duration: duration))
    }
}

private struct ProjectsUndoNoticeModifier: ViewModifier {
    @Binding var notice: ProjectsUndoNotice?
    let duration: Duration
    @State private var isHeld = false

    /// The timer restarts when the notice changes or when the pointer or finger lets go of it.
    private struct TimerKey: Equatable {
        let id: UUID?
        let held: Bool
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let current = notice {
                    ProjectsUndoBanner(
                        message: current.message,
                        onUndo: current.undo == nil
                            ? nil
                            : { ProjectsUndoNoticeRule.use(&notice, id: current.id)?() },
                        onDismiss: { ProjectsUndoNoticeRule.end(&notice, id: current.id) },
                        onHoldChange: { isHeld = $0 }
                    )
                    .padding(Spacing.space3)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .purlayAnimation(.smooth, value: notice?.id)
            // A word that goes while the pointer is on it does not leave the next one held.
            .onChange(of: notice?.id) { _, _ in isHeld = false }
            .task(id: TimerKey(id: notice?.id, held: isHeld)) {
                guard let id = notice?.id, !isHeld else { return }
                // A cancelled sleep only means the notice changed, was held or the screen left; either way nothing is owed.
                try? await Task.sleep(for: duration)
                ProjectsUndoNoticeRule.end(&notice, id: id)
            }
    }
}
