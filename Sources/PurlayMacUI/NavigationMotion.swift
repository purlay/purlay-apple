#if os(macOS)
import AppKit
import PurlayTokens
import QuartzCore
import SwiftUI

/// A single cadence for navigation. Short travel keeps text legible while preserving the direction of a change.
enum NavigationMotion {
    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? Motion.easingStandard.animation(Motion.durationHover)
            : .smooth(duration: Motion.durationStep.seconds + Motion.durationCollapse.seconds / 3, extraBounce: 0)
    }
}

struct PaneTransition: ViewModifier {
    var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        // "Forward" is towards the trailing edge, which is the left in a right-to-left language.
        let sign: Double = (forward ? 1 : -1) * (direction == .rightToLeft ? -1 : 1)
        return content.transition(
            reduceMotion
                ? .opacity
                : .asymmetric(
                    insertion: .opacity.combined(with: .offset(x: sign * (Spacing.space4 + Stroke.strokeFocus))),
                    removal: .opacity.combined(with: .offset(x: -sign * Spacing.space3))))
    }
}

/// What the window shows is replaced at once and fades in. SwiftUI's own animations lay the whole window out again on every frame,
/// which stalled each switch; this fade is a layer's, played by the render server, so it stays smooth while the page is built.
private struct FadeCurtain<Value: Equatable>: NSViewRepresentable {
    let color: TokenColor
    let value: Value

    func makeCoordinator() -> Coordinator { Coordinator(value) }

    func makeNSView(context: Context) -> CurtainView { CurtainView(color: color) }

    func updateNSView(_ view: CurtainView, context: Context) {
        guard context.coordinator.value != value else { return }
        context.coordinator.value = value
        view.reveal()
    }

    final class Coordinator {
        var value: Value
        init(_ value: Value) { self.value = value }
    }
}

private final class CurtainView: NSView {
    private let curtain = CALayer()
    private let color: NSColor

    init(color: TokenColor) {
        self.color = color.nsColor
        super.init(frame: .zero)
        wantsLayer = true
        curtain.opacity = 0
        layer?.addSublayer(curtain)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func layout() {
        super.layout()
        LayerMotion.still { curtain.frame = bounds }
    }

    /// Covers what was there and clears from what is there now. The layer itself rests clear, whatever becomes of the animation.
    func reveal() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            LayerMotion.still { curtain.backgroundColor = color.cgColor }
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = Motion.durationModule.seconds
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        curtain.add(fade, forKey: "reveal")
    }
}

enum LayerMotion {
    /// Sets a layer's values without the animation Core Animation gives each change by itself.
    static func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

extension View {
    /// Fades this content in whenever `value` changes, over the ground it stands on.
    func fadesIn(on value: some Equatable, over color: TokenColor) -> some View {
        transaction(value: value) { $0.animation = nil }
            .overlay { FadeCurtain(color: color, value: value).allowsHitTesting(false).accessibilityHidden(true) }
    }
}
#endif
