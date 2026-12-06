import SwiftUI

/// The "Closed gate" logo mark: an arch with a solid door inside it. One shape, so it takes
/// any size and any single colour: `ClosedGateMark().fill(…).frame(width: 18, height: 18)`.
///
/// Drawn on a 48-unit square, centred in the given rectangle: a 6-unit arch, a
/// 6-unit gap and a 12-unit door. The menu bar item has its own 18 pt drawing
/// (`MenuBarGlyphShape`), because these proportions do not fall on whole pixels there.
///
/// Made of two parts that the Welcome animation draws on their own (`GateAnimation`): the
/// arch's centre line (`ClosedGateArch`), stroked here, and the door (`ClosedGateDoor`).
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct ClosedGateMark: Shape {
    /// The side of the square the mark and its parts are drawn on.
    static let unitSize: CGFloat = 48

    func path(in rect: CGRect) -> Path {
        // The same stroke as before the mark was split in two.
        var mark = ClosedGateArch().path(in: rect).strokedPath(ClosedGateArch.strokeStyle(in: rect))
        mark.addPath(ClosedGateDoor().path(in: rect))
        return mark
    }

    /// How many points one unit of the 48-unit square is, in this rectangle.
    static func scale(in rect: CGRect) -> CGFloat {
        min(rect.width, rect.height) / unitSize
    }

    /// A point of the 48-unit square, with the square centred in this rectangle.
    static func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
        // Gotcha: the same arithmetic, in the same order, as the single path the mark used
        // to be, so the split changes no pixel.
        let unit = ClosedGateMark.scale(in: rect)
        let origin = CGPoint(x: rect.midX - unitSize * unit / 2, y: rect.midY - unitSize * unit / 2)
        return CGPoint(x: origin.x + x * unit, y: origin.y + y * unit)
    }
}
