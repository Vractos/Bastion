import SwiftUI

/// The arch of the Closed gate mark, as its centre line: up from the left sill, over the
/// top and down to the right sill (`M9 42V24a15 15 0 0 1 30 0V42` on the mark's 48-unit
/// square, centred in the given rectangle).
///
/// Not filled but stroked, with `strokeStyle(in:)`. `ClosedGateMark` strokes it
/// whole; the Welcome animation strokes a growing `trim` of it, so the arch draws itself
/// from the left sill (`GateAnimation`).
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct ClosedGateArch: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            ClosedGateMark.point(x, y, in: rect)
        }

        // Gotcha: `clockwise: false` is what goes over the top here, because the y axis
        // points down.
        var arch = Path()
        arch.move(to: point(9, 42))
        arch.addLine(to: point(9, 24))
        arch.addArc(
            center: point(24, 24), radius: 15 * ClosedGateMark.scale(in: rect), startAngle: .degrees(180),
            endAngle: .degrees(0), clockwise: false
        )
        arch.addLine(to: point(39, 42))
        return arch
    }

    /// The stroke the arch is drawn with in this rectangle: 6 units of the 48-unit square
    /// wide, with butt caps, so its legs end flat on the sill.
    static func strokeStyle(in rect: CGRect) -> StrokeStyle {
        StrokeStyle(lineWidth: 6 * ClosedGateMark.scale(in: rect), lineCap: .butt, lineJoin: .miter)
    }
}
