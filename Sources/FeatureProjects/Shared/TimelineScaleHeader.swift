import Observation
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Where the Timeline's grid is scrolled to. Only the scale and the grid's backdrop read it, so a scroll redraws those two and
/// never lays the rows out again.
@Observable
@MainActor
final class TimelineScrollState {
    var offset: CGPoint = .zero
    var viewport: CGSize = .zero
}

/// The sticky scale over the grid: months or years on the top line, days, weeks, months or quarters on the bottom one, and
/// today's flag on the day line. Drawn for the days in sight only, from where the grid is scrolled to.
struct TimelineScaleHeader: View {
    let geometry: TimelineGeometry
    let zoom: TimelineZoom
    let today: Int
    let weekStart: Int
    let speech: TimelineSpeech
    let scroll: TimelineScrollState

    var body: some View {
        let offsetX = scroll.offset.x
        let todayFlag = Text(ProjectsWords.timelineTodayFlag(speech.day(today)))
        Canvas { context, size in
            draw(in: &context, size: size, offsetX: offsetX, todayFlag: todayFlag)
        }
        .background(Brand.workHead)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Brand.workDivider).frame(height: Stroke.strokeHairline)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, offsetX: CGFloat, todayFlag: Text) {
        let from = max(geometry.first, geometry.day(at: max(0, offsetX)) - 1)
        let to = min(geometry.last, geometry.day(at: offsetX + size.width) + 1)
        guard from <= to else { return }
        let ticks = TimelineScale.ticks(zoom: zoom, from: from, to: to, weekStart: weekStart)
        let middle = size.height / 2
        let inset = Spacing.space1_5

        // The top line: each label stays in sight while its stretch is, as a sticky heading does.
        for tick in ticks.top {
            let start = geometry.x(tick.day) - offsetX
            let end = geometry.x(tick.day + tick.days) - offsetX
            let label = context.resolve(
                Text(verbatim: zoom == .day || zoom == .week ? speech.monthYear(tick.day) : speech.year(tick.day))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.ink))
            let width = label.measure(in: size).width
            let x = min(max(start, 0) + inset, end - width - inset)
            context.draw(label, at: CGPoint(x: x, y: middle / 2), anchor: .leading)
            if start > 0 {
                context.fill(
                    Path(CGRect(x: start, y: 0, width: Stroke.strokeHairline, height: middle)),
                    with: .color(Brand.workDivider))
            }
        }

        // The bottom line: a mark at each start, and the label when it fits its stretch.
        for tick in ticks.bottom {
            let start = geometry.x(tick.day) - offsetX
            let span = CGFloat(tick.days) * geometry.dayWidth
            context.fill(
                Path(CGRect(x: start, y: middle, width: Stroke.strokeHairline, height: middle)),
                with: .color(Brand.workDivider))
            let isWeekend = zoom == .day && TimelineDays.isWeekend(tick.day)
            let label = context.resolve(
                Text(verbatim: bottomLabel(tick, span: span))
                    .font(.caption2)
                    .foregroundStyle(isWeekend ? Brand.inkSubtle : Brand.inkMuted))
            let width = label.measure(in: size).width
            guard width + inset <= span else { continue }
            if zoom == .day {
                context.draw(label, at: CGPoint(x: start + span / 2, y: middle * 1.5), anchor: .center)
            } else {
                context.draw(label, at: CGPoint(x: start + inset, y: middle * 1.5), anchor: .leading)
            }
        }

        // Today's flag on the day line, over the day's label.
        guard (from...to).contains(today) else { return }
        let center = geometry.x(today) + geometry.dayWidth / 2 - offsetX
        let flag = context.resolve(todayFlag.font(.caption2.weight(.semibold)).foregroundStyle(Brand.timelineTodayInk))
        let flagSize = flag.measure(in: size)
        let box = CGRect(
            x: center - flagSize.width / 2 - Spacing.space1_5,
            y: middle * 1.5 - flagSize.height / 2 - Spacing.space0_5,
            width: flagSize.width + Spacing.space1_5 * 2,
            height: flagSize.height + Spacing.space0_5 * 2)
        context.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(Brand.timelineToday))
        context.draw(flag, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
    }

    private func bottomLabel(_ tick: TimelineTick, span: CGFloat) -> String {
        switch zoom {
        case .day: geometry.dayWidth >= 40 ? speech.weekdayAndDay(tick.day) : speech.dayOfMonth(tick.day)
        case .week: speech.day(tick.day)
        case .month: speech.month(tick.day, wide: span > 64)
        case .quarter: speech.quarter(tick.day)
        }
    }
}

/// What lies under the rows: the weekends shaded, a line at each mark of the scale and under each row, and today's line.
struct TimelineGridBackdrop: View {
    let geometry: TimelineGeometry
    let zoom: TimelineZoom
    let today: Int
    let weekStart: Int
    let rowCount: Int
    let rowHeight: CGFloat
    let scroll: TimelineScrollState

    var body: some View {
        let offset = scroll.offset
        Canvas { context, size in
            draw(in: &context, size: size, offset: offset)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, offset: CGPoint) {
        let from = max(geometry.first, geometry.day(at: max(0, offset.x)) - 1)
        let to = min(geometry.last, geometry.day(at: offset.x + size.width) + 1)
        guard from <= to else { return }
        let contentHeight = CGFloat(rowCount) * rowHeight
        let bottom = min(size.height, contentHeight - offset.y)

        // Weekends are shaded while a day is wide enough to tell; farther out they would be a comb.
        if zoom == .day || zoom == .week {
            for saturday in TimelineScale.weekends(from: from, to: to) {
                let x = geometry.x(saturday) - offset.x
                context.fill(
                    Path(CGRect(x: x, y: 0, width: geometry.dayWidth * 2, height: size.height)),
                    with: .color(Brand.timelineWeekend))
            }
        }

        for tick in TimelineScale.ticks(zoom: zoom, from: from, to: to, weekStart: weekStart).bottom {
            let x = geometry.x(tick.day) - offset.x
            context.fill(
                Path(CGRect(x: x, y: 0, width: Stroke.strokeHairline, height: size.height)),
                with: .color(Brand.workDivider.opacity(0.5)))
        }

        if rowHeight > 0, bottom > 0 {
            var row = max(1, Int((offset.y / rowHeight).rounded(.down)))
            while CGFloat(row) * rowHeight - offset.y <= bottom {
                let y = CGFloat(row) * rowHeight - offset.y
                context.fill(
                    Path(CGRect(x: 0, y: y, width: size.width, height: Stroke.strokeHairline)),
                    with: .color(Brand.workDivider.opacity(0.6)))
                row += 1
            }
        }

        if (from...to).contains(today) {
            let x = geometry.x(today) + geometry.dayWidth / 2 - offset.x
            context.fill(
                Path(CGRect(x: x - Stroke.strokeFocus / 2, y: 0, width: Stroke.strokeFocus, height: size.height)),
                with: .color(Brand.timelineToday))
        }
    }
}
