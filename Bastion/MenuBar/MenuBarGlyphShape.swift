import SwiftUI

/// The menu bar item's own drawing of the Closed gate mark, on an 18-unit square: a 2-unit
/// arch around a 10-unit opening, and during a session a 6-unit door 2 units inside it. The
/// paths are:
///
///     arch  M2 16V9 A7 7 0 0 1 16 9 V16 H14 V9 A5 5 0 0 0 4 9 V16Z
///     door  M6 16V9 A3 3 0 0 1 12 9 V16Z
///
/// Not `ClosedGateMark` scaled down: at 18 pt its 48-unit proportions put the edges between
/// pixels. Here every vertical edge lies on a whole pixel at 1x and 2x, and only the curves
/// are smoothed.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct MenuBarGlyphShape: Shape {
    private static let unitSize: CGFloat = 18

    var showsDoor: Bool

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / MenuBarGlyphShape.unitSize
        let origin = CGPoint(
            x: rect.midX - MenuBarGlyphShape.unitSize * scale / 2,
            y: rect.midY - MenuBarGlyphShape.unitSize * scale / 2
        )
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }
        let center = point(9, 9)

        // Gotcha: `clockwise: false` is what goes over the top here, because the y axis
        // points down. The inner edge runs back the other way, so the arch is one outline.
        var mark = Path()
        mark.move(to: point(2, 16))
        mark.addLine(to: point(2, 9))
        mark.addArc(
            center: center, radius: 7 * scale, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false
        )
        mark.addLine(to: point(16, 16))
        mark.addLine(to: point(14, 16))
        mark.addLine(to: point(14, 9))
        mark.addArc(
            center: center, radius: 5 * scale, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true
        )
        mark.addLine(to: point(4, 16))
        mark.closeSubpath()

        if showsDoor {
            mark.move(to: point(6, 16))
            mark.addLine(to: point(6, 9))
            mark.addArc(
                center: center, radius: 3 * scale, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false
            )
            mark.addLine(to: point(12, 16))
            mark.closeSubpath()
        }
        return mark
    }
}
