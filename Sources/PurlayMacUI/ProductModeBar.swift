#if os(macOS)
import AppKit
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import QuartzCore
import SwiftUI

/// Switches between Purlay Chat and Purlay Projects inside the left sidebar when both modules are enabled.
enum ProductMode: String, CaseIterable, Hashable {
    case chat
    case projects

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right"
        case .projects: "folder.badge.gearshape"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .chat: SharedWords.chat
        case .projects: ProjectsWords.projects
        }
    }
}

struct ProductModeBar: View {
    let model: AppModel
    let returnToChat: () -> Void
    @State private var mode: ProductMode = .chat
    @State private var hovered: ProductMode?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ProductMode.allCases, id: \.self) { option in
                side(option)
            }
        }
        .background {
            ModeKnob(index: ProductMode.allCases.firstIndex(of: mode) ?? 0, reduceMotion: reduceMotion)
        }
        .padding(Spacing.space0_5)
        .background(SidebarTone.well, in: .capsule)
        .overlay {
            if contrast == .increased {
                Capsule().strokeBorder(Brand.borderStrong, lineWidth: Stroke.strokeHairline)
            }
        }
        .onAppear { mode = open }
        .onChange(of: model.projectsOpen) { mode = open }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Workspace mode"))
    }

    private var open: ProductMode { model.projectsOpen ? .projects : .chat }

    private func side(_ option: ProductMode) -> some View {
        let chosen = option == mode
        return Button {
            choose(option)
        } label: {
            Label {
                Text(option.title)
            } icon: {
                Image(systemName: option.symbol)
                    .foregroundStyle(chosen ? Brand.accentText : Brand.quietInk(contrast))
            }
            .purlayFont(size: 13.5, weight: chosen ? .semibold : .medium)
            .lineLimit(1)
            .foregroundStyle(chosen || hovered == option ? Brand.ink : Brand.quietInk(contrast))
            .padding(.horizontal, Spacing.space3)
            .frame(maxWidth: .infinity, minHeight: Size.sizeControl)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? option : (hovered == option ? nil : hovered) }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// The knob sets off first and the page follows two frames later: building a page holds the main thread, and what the render
    /// server was already given keeps moving meanwhile.
    private func choose(_ option: ProductMode) {
        guard option != mode else { return }
        PurlayFocus.clear()
        mode = option
        Task {
            try? await Task.sleep(for: .milliseconds(32))
            guard mode == option, open != option else { return }
            switch option {
            case .chat: returnToChat()
            case .projects: await model.openProjects()
            }
        }
    }
}

/// The chosen side's knob, a layer that the render server moves.
private struct ModeKnob: NSViewRepresentable {
    let index: Int
    let reduceMotion: Bool

    func makeNSView(context: Context) -> KnobView { KnobView(index: index) }

    func updateNSView(_ view: KnobView, context: Context) { view.move(to: index, animated: !reduceMotion) }
}

private final class KnobView: NSView {
    private let knob = CALayer()
    private var index: Int

    init(index: Int) {
        self.index = index
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        knob.borderWidth = Stroke.strokeHairline
        knob.shadowOpacity = 0.08
        knob.shadowRadius = 2
        knob.shadowOffset = CGSize(width: 0, height: -1)
        layer?.addSublayer(knob)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func layout() {
        super.layout()
        LayerMotion.still { place() }
        paint()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }

    func move(to next: Int, animated: Bool) {
        guard next != index else { return }
        index = next
        let from = (knob.presentation() ?? knob).position
        LayerMotion.still { place() }
        guard animated else { return }
        let slide = CASpringAnimation(perceptualDuration: Motion.durationPanel.seconds, bounce: 0)
        slide.keyPath = "position"
        slide.fromValue = from
        slide.toValue = knob.position
        slide.duration = slide.settlingDuration
        knob.add(slide, forKey: "slide")
    }

    private func place() {
        let count = CGFloat(ProductMode.allCases.count)
        let width = bounds.width / count
        let column = userInterfaceLayoutDirection == .rightToLeft ? count - 1 - CGFloat(index) : CGFloat(index)
        knob.frame = CGRect(x: column * width, y: 0, width: width, height: bounds.height)
        knob.cornerRadius = bounds.height / 2
        knob.shadowPath = CGPath(
            roundedRect: knob.bounds, cornerWidth: knob.cornerRadius, cornerHeight: knob.cornerRadius, transform: nil)
    }

    private func paint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            LayerMotion.still {
                knob.backgroundColor = NativePalette.sidebarLifted.nsColor.cgColor
                knob.borderColor = Colors.borderDefault.nsColor.cgColor
            }
        }
    }
}
#endif
