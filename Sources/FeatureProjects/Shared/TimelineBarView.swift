import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// One leaf item on its days (D-398): a bar in its status's tone, a hatched bar whose start is assumed, a milestone for a due day
/// alone, an open bar fading out for a start alone. With a pointer it is dragged to other days a day at a time and made longer
/// or shorter by its edges (D-408, D-412); with a keyboard the arrows move it (D-407). Escape puts a drag back.
struct TimelineBarView: View {
    let item: WorkItem
    let span: TimelineSpan
    let geometry: TimelineGeometry
    let tone: PurlayTone
    let barHeight: CGFloat
    let rowHeight: CGFloat
    /// A pointer may drag it and its edges: never on a phone, never a stage.
    let canDrag: Bool
    /// The arrow keys may move it: never a stage.
    let canMove: Bool
    let sentence: String
    let speech: TimelineSpeech
    let focus: FocusState<Uuid?>.Binding
    let onOpen: () -> Void
    let onCommit: (TimelineDates) -> Void

    @GestureState private var moveDays = 0
    @GestureState private var startDays = 0
    @GestureState private var endDays = 0
    @State private var isCancelled = false
    @State private var isHovering = false
    @Environment(\.colorSchemeContrast) private var contrast

    /// An edge is offered from this width of a bar on, so it never covers the whole bar.
    private static let edgesFrom: CGFloat = 32

    private var dates: TimelineDates { TimelineDates(startsOn: item.startsOn, dueOn: item.dueOn) }
    private var isDone: Bool { item.state == .done }
    private var isFocused: Bool { focus.wrappedValue == item.id }
    private var isDragging: Bool { moveDays != 0 || startDays != 0 || endDays != 0 }

    private var minimumWidth: CGFloat { Spacing.space1_5 }

    private var hasEdges: Bool {
        canDrag && span.kind == .bar && CGFloat(span.length) * geometry.dayWidth >= Self.edgesFrom
    }

    /// With a pointer: always on the Mac, while one hovers on an iPad (a touch never hovers, so a touch scrolls the grid).
    private var pointerDragEnabled: Bool {
        #if os(macOS)
        canDrag
        #else
        canDrag && (isHovering || isDragging)
        #endif
    }

    var body: some View {
        let move = isCancelled ? 0 : moveDays
        let grownStart = isCancelled ? 0 : startDays
        let grownEnd = isCancelled ? 0 : endDays
        let shownStart = span.start + move + grownStart
        let shownEnd = span.end + move + grownEnd
        let shown = TimelineSpan(kind: span.kind, start: shownStart, end: shownEnd)
        let frame = geometry.frame(of: shown, minimum: minimumWidth)

        HStack(spacing: Spacing.space1_5) {
            mark(width: frame.width)
            trailingLabel(width: frame.width, resizing: grownStart != 0 || grownEnd != 0, shown: shown)
        }
        .frame(height: rowHeight)
        .offset(x: span.kind == .milestone ? frame.x + (geometry.dayWidth - barHeight) / 2 : frame.x)
    }

    /// A done bar is drawn in the neutral tone with a check before its title, never faded: its words keep their contrast
    /// (A11Y-09) and the check, not the colour alone, says it is done.
    private var look: PurlayTone { isDone ? .neutral : tone }

    // MARK: The mark

    @ViewBuilder
    private func mark(width: CGFloat) -> some View {
        let base = shape(width: width)
            .overlay {
                if isFocused {
                    focusRing
                }
            }
            .overlay(alignment: .leading) { edge(.start) }
            .overlay(alignment: .trailing) { edge(.end) }
            .frame(height: rowHeight)
            .contentShape(.rect)
            .focusable(canMove, interactions: .edit)
            .focused(focus, equals: item.id)
            .focusEffectDisabled()
            .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
                guard canMove else { return .ignored }
                let next = TimelineMove.afterKey(
                    dates,
                    forward: press.key == .rightArrow,
                    shift: press.modifiers.contains(.shift),
                    option: press.modifiers.contains(.option),
                    command: press.modifiers.contains(.command))
                guard let next else { return .ignored }
                onCommit(next)
                return .handled
            }
            .onKeyPress(.escape) {
                guard isDragging else { return .ignored }
                isCancelled = true
                return .handled
            }
            .onKeyPress(.return) {
                onOpen()
                return .handled
            }
            .timelineBarTaps(
                choose: { focus.wrappedValue = item.id },
                open: onOpen
            )
            .gesture(moveGesture, isEnabled: pointerDragEnabled)
            .onHover { isHovering = $0 }
            .help(Text(sentence))
        #if os(iOS)
        base.hoverEffect(.highlight)
        #else
        base
        #endif
    }

    @ViewBuilder
    private func shape(width: CGFloat) -> some View {
        let edgeColor = contrast == .increased ? Brand.borderStrong : look.edge
        switch span.kind {
        case .milestone:
            RoundedRectangle(cornerRadius: Radius.radius1 / 2)
                .fill(look.dot)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radius1 / 2)
                        .strokeBorder(edgeColor, lineWidth: Stroke.strokeHairline)
                }
                .frame(width: barHeight * 0.7, height: barHeight * 0.7)
                .rotationEffect(.degrees(45))
                .frame(width: barHeight, height: barHeight)
        case .bar:
            RoundedRectangle(cornerRadius: Radius.radius1)
                .fill(look.background)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: Radius.radius1 / 2)
                        .fill(look.dot)
                        .frame(width: Stroke.strokeFocus * 1.5)
                        .padding(.vertical, Spacing.space0_5)
                        .padding(.leading, Spacing.space0_5)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radius1)
                        .strokeBorder(edgeColor, lineWidth: Stroke.strokeHairline)
                }
                .overlay(alignment: .leading) { insideTitle(width: width) }
                .frame(width: width, height: barHeight)
        case .assumed:
            RoundedRectangle(cornerRadius: Radius.radius1)
                .fill(look.background)
                .overlay {
                    TimelineHatch()
                        .stroke(Brand.timelineHatch, lineWidth: Stroke.strokeHairline)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.radius1))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radius1)
                        .strokeBorder(edgeColor, style: StrokeStyle(lineWidth: Stroke.strokeHairline, dash: [3, 2]))
                }
                .overlay(alignment: .leading) { insideTitle(width: width) }
                .frame(width: width, height: barHeight)
        case .open:
            UnevenRoundedRectangle(topLeadingRadius: Radius.radius1, bottomLeadingRadius: Radius.radius1)
                .fill(
                    LinearGradient(
                        colors: [look.background, look.background.opacity(0)],
                        startPoint: .leading,
                        endPoint: .trailing)
                )
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: Radius.radius1 / 2)
                        .fill(look.dot)
                        .frame(width: Stroke.strokeFocus * 1.5)
                        .padding(.vertical, Spacing.space0_5)
                        .padding(.leading, Spacing.space0_5)
                }
                .overlay(alignment: .leading) { insideTitle(width: width) }
                .frame(width: width, height: barHeight)
        }
    }

    private var focusRing: some View {
        RoundedRectangle(cornerRadius: Radius.radius1 + Stroke.strokeFocus)
            .strokeBorder(Brand.focusRing, lineWidth: Stroke.strokeFocus)
            .padding(-Stroke.strokeFocus * 1.5)
            .allowsHitTesting(false)
    }

    /// The title inside a bar wide enough to hold some of it; a narrower one says it after its end.
    @ViewBuilder
    private func insideTitle(width: CGFloat) -> some View {
        if showsTitleInside(width: width) {
            titleText
                .font(.caption.weight(.medium))
                .foregroundStyle(look.ink)
                .lineLimit(1)
                .padding(.leading, Spacing.space2)
                .padding(.trailing, Spacing.space1_5)
                .frame(width: width, alignment: .leading)
                .allowsHitTesting(false)
        }
    }

    /// The title, after a check when the item is done.
    private var titleText: some View {
        HStack(spacing: Spacing.space1) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .accessibilityHidden(true)
            }
            Text(item.title)
        }
    }

    private func showsTitleInside(width: CGFloat) -> Bool {
        span.kind != .milestone && width >= 72
    }

    @ViewBuilder
    private func trailingLabel(width: CGFloat, resizing: Bool, shown: TimelineSpan) -> some View {
        if resizing {
            Text(verbatim: speech.spanWithLength(shown.start, shown.end))
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, Spacing.space1_5)
                .padding(.vertical, Spacing.space0_5)
                .background(Brand.surfaceRaised2, in: .capsule)
                .overlay { Capsule().strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline) }
                .fixedSize()
                .allowsHitTesting(false)
        } else if !showsTitleInside(width: width) {
            titleText
                .font(.caption)
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
                .fixedSize()
                .allowsHitTesting(false)
        } else if span.kind == .assumed || span.kind == .open {
            Text(span.kind == .assumed ? ProjectsWords.timelineAssumedShort : ProjectsWords.timelineNoDueDate)
                .font(.caption2)
                .foregroundStyle(Brand.inkSubtle)
                .lineLimit(1)
                .fixedSize()
                .allowsHitTesting(false)
        }
    }

    // MARK: Pointer

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: Spacing.space1, coordinateSpace: .global)
            .updating($moveDays) { value, state, _ in
                state = TimelineMove.daysDragged(distance: value.translation.width, dayWidth: geometry.dayWidth)
            }
            .onChanged { _ in
                if focus.wrappedValue != item.id { focus.wrappedValue = item.id }
            }
            .onEnded { value in
                defer { isCancelled = false }
                guard !isCancelled else { return }
                let days = TimelineMove.daysDragged(distance: value.translation.width, dayWidth: geometry.dayWidth)
                if let next = TimelineMove.moved(dates, by: days) { onCommit(next) }
            }
    }

    @ViewBuilder
    private func edge(_ side: TimelineEdge) -> some View {
        if hasEdges {
            let grip = Rectangle()
                .fill(.clear)
                .frame(width: Spacing.space2, height: barHeight)
                .contentShape(.rect)
                .gesture(edgeGesture(side), isEnabled: pointerDragEnabled)
            #if os(macOS)
            grip.pointerStyle(.columnResize)
            #else
            grip
            #endif
        }
    }

    private func edgeGesture(_ side: TimelineEdge) -> some Gesture {
        DragGesture(minimumDistance: Spacing.space1, coordinateSpace: .global)
            .updating(side == .start ? $startDays : $endDays) { value, state, _ in
                let days = TimelineMove.daysDragged(distance: value.translation.width, dayWidth: geometry.dayWidth)
                state = TimelineMove.edgeDays(days, edge: side, length: span.length)
            }
            .onEnded { value in
                defer { isCancelled = false }
                guard !isCancelled else { return }
                let dragged = TimelineMove.daysDragged(distance: value.translation.width, dayWidth: geometry.dayWidth)
                let days = TimelineMove.edgeDays(dragged, edge: side, length: span.length)
                if let next = TimelineMove.resized(dates, edge: side, by: days) { onCommit(next) }
            }
    }
}

/// The diagonal lines of a bar whose start is assumed.
struct TimelineHatch: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = Spacing.space1_5
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += step
        }
        return path
    }
}

extension View {
    /// On the Mac a click chooses a bar, so its keys work, and a double click opens it, as Calendar does; a touch opens it.
    fileprivate func timelineBarTaps(choose: @escaping () -> Void, open: @escaping () -> Void) -> some View {
        #if os(macOS)
        onTapGesture(count: 2, perform: open)
            .onTapGesture(perform: choose)
        #else
        onTapGesture {
            choose()
            open()
        }
        #endif
    }
}
