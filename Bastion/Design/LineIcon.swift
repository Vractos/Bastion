import SwiftUI

/// The app's small line icons, drawn from their own paths: round-ended lines of
/// about 1.5 units on a square of 8, 10, 12, 14 or 16 units. One shape, so an icon takes the
/// colour of the text beside it: `LineIcon(.clock).sized().foregroundStyle(…)`.
///
/// Gotcha: not SF Symbols. Their lines are thinner than the text beside them, the clock's
/// hands point elsewhere, the padlock is taller and narrower, and `slider.horizontal.3` has
/// three sliders where this icon has two.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct LineIcon: Shape {
    enum Glyph {
        /// Sidebar, 16 units: a clock face at about four o'clock.
        case navClock
        /// Sidebar, 16 units: three lines, each after a dot.
        case navList
        /// Sidebar, 16 units: a calendar page with two rings.
        case navCalendar
        /// Sidebar, 16 units: an hourglass between two bars.
        case navHourglass
        /// Sidebar, 16 units: two sliders, the upper knob on the right, the lower on the left.
        case navSliders
        /// 14 units: something is waiting (a pending change, an early end).
        case clock
        /// 14 units: a Locked session, above its countdown.
        case padlock
        /// 14 units: a part of the system that works.
        case check
        /// 14 units: three dots, the button of a list's menu.
        case more
        /// 14 units: an exclamation mark, the background service that does not answer.
        case attention
        /// 12 units: the clock beside a caption.
        case smallClock
        /// 12 units: the padlock beside a caption or inside a control.
        case smallPadlock
        /// 12 units: a chosen list.
        case smallCheck
        /// 12 units: add something.
        case plus
        /// 12 units: goes somewhere else.
        case chevronRight
        /// 12 units: a site of its own, beside its name in the Lists and sites picker.
        case globe
        /// 10 units: opens a menu.
        case chevronDown
        /// 10 units: the "+ Site" chip of the Lists and sites picker.
        case smallPlus
        /// 8 units: removes a site chip.
        case smallX

        /// The side of the square the icon is drawn on, in points.
        var unitSize: CGFloat {
            switch self {
            case .navClock, .navList, .navCalendar, .navHourglass, .navSliders: 16
            case .clock, .padlock, .check, .more, .attention: 14
            case .smallClock, .smallPadlock, .smallCheck, .plus, .chevronRight, .globe: 12
            case .chevronDown, .smallPlus: 10
            case .smallX: 8
            }
        }
    }

    let glyph: Glyph

    init(_ glyph: Glyph) {
        self.glyph = glyph
    }

    /// The icon at the size it is drawn for.
    @MainActor func sized() -> some View {
        frame(width: glyph.unitSize, height: glyph.unitSize)
    }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / glyph.unitSize
        let placement = CGAffineTransform(
            translationX: rect.midX - glyph.unitSize * scale / 2,
            y: rect.midY - glyph.unitSize * scale / 2
        )
        .scaledBy(x: scale, y: scale)
        return unitPath.applying(placement)
    }

    /// The icon on its own square, as outlines to fill.
    private var unitPath: Path {
        switch glyph {
        case .navClock:
            LineIcon.clock(
                centre: CGPoint(x: 8, y: 8), radius: 6.25, hands: [(8, 4.5), (8, 8), (10.25, 9.5)], width: 1.5
            )
        case .navList:
            LineIcon.list
        case .navCalendar:
            LineIcon.calendar
        case .navHourglass:
            LineIcon.hourglass
        case .navSliders:
            LineIcon.sliders
        case .clock:
            LineIcon.clock(centre: CGPoint(x: 7, y: 7), radius: 5.5, hands: [(7, 4), (7, 7), (9, 8.25)], width: 1.5)
        case .smallClock:
            LineIcon.clock(centre: CGPoint(x: 6, y: 6), radius: 4.6, hands: [(6, 3.6), (6, 6), (7.6, 7)], width: 1.4)
        case .padlock:
            LineIcon.padlock(
                body: CGRect(x: 2.5, y: 6, width: 9, height: 6.25), cornerRadius: 1.75,
                shackleCentre: CGPoint(x: 7, y: 4.5), shackleRadius: 2.5, width: 1.5
            )
        case .smallPadlock:
            LineIcon.padlock(
                body: CGRect(x: 2.25, y: 5.25, width: 7.5, height: 5.25), cornerRadius: 1.5,
                shackleCentre: CGPoint(x: 6, y: 3.9), shackleRadius: 2, width: 1.4
            )
        case .check:
            LineIcon.line([(3, 7.4), (5.7, 10.1), (11, 4.2)], width: 1.6)
        case .smallCheck:
            LineIcon.line([(2.5, 6.4), (4.8, 8.7), (9.5, 3.5)], width: 1.6)
        case .more:
            LineIcon.merged([3, 7, 11].map { Path(ellipseIn: CGRect(x: $0 - 1.25, y: 5.75, width: 2.5, height: 2.5)) })
        case .attention:
            LineIcon.merged([
                LineIcon.line([(7, 3.2), (7, 7.8)], width: 1.6),
                Path(ellipseIn: CGRect(x: 6, y: 9.6, width: 2, height: 2)),
            ])
        case .plus:
            LineIcon.merged([
                LineIcon.line([(6, 2.5), (6, 9.5)], width: 1.5),
                LineIcon.line([(2.5, 6), (9.5, 6)], width: 1.5),
            ])
        case .chevronRight:
            LineIcon.line([(4.5, 2.75), (7.75, 6), (4.5, 9.25)], width: 1.5)
        case .chevronDown:
            LineIcon.line([(2.5, 3.75), (5, 6.25), (7.5, 3.75)], width: 1.4)
        case .globe:
            LineIcon.globe
        case .smallPlus:
            LineIcon.merged([
                LineIcon.line([(5, 1.5), (5, 8.5)], width: 1.4),
                LineIcon.line([(1.5, 5), (8.5, 5)], width: 1.4),
            ])
        case .smallX:
            LineIcon.merged([
                LineIcon.line([(1.5, 1.5), (6.5, 6.5)], width: 1.4),
                LineIcon.line([(6.5, 1.5), (1.5, 6.5)], width: 1.4),
            ])
        }
    }

    // MARK: - Glyphs made of several parts

    private static var list: Path {
        let rows: [CGFloat] = [4, 8, 12]
        let lines = rows.map { line([(6, $0), (13.5, $0)], width: 1.5) }
        let dots = rows.map { Path(ellipseIn: CGRect(x: 1.75, y: $0 - 1, width: 2, height: 2)) }
        return merged(lines + dots)
    }

    private static var calendar: Path {
        merged([
            Path(roundedRect: CGRect(x: 2, y: 3, width: 12, height: 11), cornerRadius: 2.25, style: .circular)
                .strokedPath(StrokeStyle(lineWidth: 1.5)),
            line([(2, 6.75), (14, 6.75)], width: 1.5),
            line([(5.25, 1.5), (5.25, 4.25)], width: 1.5),
            line([(10.75, 1.5), (10.75, 4.25)], width: 1.5),
        ])
    }

    /// The path: a bar at the top and one at the bottom, and between them two bulbs
    /// whose sides curve in to meet at the centre.
    private static var hourglass: Path {
        merged([
            line([(4, 2), (12, 2)], width: 1.5),
            line([(4, 14), (12, 14)], width: 1.5),
            hourglassBulb(barY: 2, shoulderY: 4.1, curveEndY: 6.6, controlYs: (5.1, 6)),
            hourglassBulb(barY: 14, shoulderY: 11.9, curveEndY: 9.4, controlYs: (10.9, 10)),
        ])
    }

    /// One half of the hourglass: down its left side from the bar, in to the centre at
    /// (8, 8), and back out up its right side.
    private static func hourglassBulb(
        barY: CGFloat, shoulderY: CGFloat, curveEndY: CGFloat, controlYs: (CGFloat, CGFloat)
    ) -> Path {
        var bulb = Path()
        bulb.move(to: CGPoint(x: 5, y: barY))
        bulb.addLine(to: CGPoint(x: 5, y: shoulderY))
        bulb.addCurve(
            to: CGPoint(x: 6.3, y: curveEndY),
            control1: CGPoint(x: 5, y: controlYs.0), control2: CGPoint(x: 5.5, y: controlYs.1)
        )
        bulb.addLine(to: CGPoint(x: 8, y: 8))
        bulb.addLine(to: CGPoint(x: 9.7, y: curveEndY))
        bulb.addCurve(
            to: CGPoint(x: 11, y: shoulderY),
            control1: CGPoint(x: 10.5, y: controlYs.1), control2: CGPoint(x: 11, y: controlYs.0)
        )
        bulb.addLine(to: CGPoint(x: 11, y: barY))
        return bulb.strokedPath(roundLine(1.5))
    }

    /// A circle with its equator and two meridians that bulge out to either side. Thinner
    /// lines (1.2) than the other icons: at 12 units, 1.5 filled the gaps between them.
    private static var globe: Path {
        var meridians = Path()
        for side: CGFloat in [1, -1] {
            meridians.move(to: CGPoint(x: 6, y: 1.3))
            meridians.addCurve(
                to: CGPoint(x: 6 + 2 * side, y: 6),
                control1: CGPoint(x: 6 + 1.4 * side, y: 2.7), control2: CGPoint(x: 6 + 2 * side, y: 4.3)
            )
            meridians.addCurve(
                to: CGPoint(x: 6, y: 10.7),
                control1: CGPoint(x: 6 + 2 * side, y: 7.7), control2: CGPoint(x: 6 + 1.4 * side, y: 9.3)
            )
        }
        return merged([
            ring(centre: CGPoint(x: 6, y: 6), radius: 4.75, width: 1.2),
            line([(1.5, 6), (10.5, 6)], width: 1.2),
            meridians.strokedPath(roundLine(1.2)),
        ])
    }

    private static var sliders: Path {
        merged([
            line([(2, 4.5), (8.5, 4.5)], width: 1.5),
            ring(centre: CGPoint(x: 10.75, y: 4.5), radius: 2, width: 1.5),
            line([(13, 4.5), (14, 4.5)], width: 1.5),
            line([(2, 11.5), (3, 11.5)], width: 1.5),
            ring(centre: CGPoint(x: 5.25, y: 11.5), radius: 2, width: 1.5),
            line([(7.5, 11.5), (14, 11.5)], width: 1.5),
        ])
    }

    private static func clock(centre: CGPoint, radius: CGFloat, hands: [(CGFloat, CGFloat)], width: CGFloat) -> Path {
        merged([ring(centre: centre, radius: radius, width: width), line(hands, width: width)])
    }

    /// A rounded body with a shackle over it. The shackle's legs come down to the top of
    /// the body from a half circle around `shackleCentre`.
    private static func padlock(
        body: CGRect, cornerRadius: CGFloat, shackleCentre: CGPoint, shackleRadius: CGFloat, width: CGFloat
    ) -> Path {
        // Gotcha: `clockwise: false` is what goes over the top here, because the y axis
        // points down.
        var shackle = Path()
        shackle.move(to: CGPoint(x: shackleCentre.x - shackleRadius, y: body.minY))
        shackle.addLine(to: CGPoint(x: shackleCentre.x - shackleRadius, y: shackleCentre.y))
        shackle.addArc(
            center: shackleCentre, radius: shackleRadius, startAngle: .degrees(180), endAngle: .degrees(0),
            clockwise: false
        )
        shackle.addLine(to: CGPoint(x: shackleCentre.x + shackleRadius, y: body.minY))
        return merged([
            Path(roundedRect: body, cornerRadius: cornerRadius, style: .circular)
                .strokedPath(StrokeStyle(lineWidth: width)),
            shackle.strokedPath(roundLine(width)),
        ])
    }

    // MARK: - Parts

    /// A line through the given points, with round ends and corners.
    private static func line(_ points: [(CGFloat, CGFloat)], width: CGFloat) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return path.strokedPath(roundLine(width))
    }

    private static func ring(centre: CGPoint, radius: CGFloat, width: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            .strokedPath(StrokeStyle(lineWidth: width))
    }

    private static func roundLine(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    /// Gotcha: a union, not `addPath`. The round end of a line reaches into the outline it
    /// touches (a slider's knob, a padlock's body), and where two outlines that run in
    /// opposite directions overlap, filling the sum of them leaves a hole.
    private static func merged(_ parts: [Path]) -> Path {
        parts.reduce(Path()) { $0.union($1) }
    }
}
