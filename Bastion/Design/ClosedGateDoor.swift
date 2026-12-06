import SwiftUI

/// The door of the Closed gate mark: a solid shape with a round top, standing on the same
/// sill as the arch (`M18 42V24a6 6 0 0 1 12 0V42Z` on the mark's 48-unit square, centred in
/// the given rectangle). Filled, never stroked.
///
/// `ClosedGateMark` draws it with the arch in one colour; the Welcome animation fills it with
/// the accent and lets it rise from the sill (`GateAnimation`).
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct ClosedGateDoor: Shape {
    /// Where the door's sill and its rounded top lie on the 48-unit square, for animations
    /// that reveal it from the bottom.
    static let sillY: CGFloat = 42
    static let topY: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            ClosedGateMark.point(x, y, in: rect)
        }

        // Gotcha: `clockwise: false` is what goes over the top here, because the y axis
        // points down.
        var door = Path()
        door.move(to: point(18, 42))
        door.addLine(to: point(18, 24))
        door.addArc(
            center: point(24, 24), radius: 6 * ClosedGateMark.scale(in: rect), startAngle: .degrees(180),
            endAngle: .degrees(0), clockwise: false
        )
        door.addLine(to: point(30, 42))
        door.closeSubpath()
        return door
    }
}
