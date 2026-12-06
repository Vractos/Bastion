import SwiftUI

/// The small check of onboarding ("Protection is on", "Allowed", the guide panel's done
/// state): two strokes, `M2.5 6.4l2.3 2.3 4.7-5.2` on a 12-unit square, centred in the given
/// rectangle. The line runs from the short stroke to the long one, so a growing `trim`
/// draws it the way a hand would.
///
/// Drawn through `DrawnCheckMark`, which strokes it (`strokeStyle(size:)`) and draws it on
/// with `drawOn` where it appears. The same points as `LineIcon.smallCheck`, kept as an open
/// line here because a `trim` needs one; the icon is an outline to fill.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and a `Shape` is asked for its path from any thread.
nonisolated struct CheckMark: Shape {
    private static let unitSize: CGFloat = 12

    /// The crossfade of a status that changes in place (spinner to check), in seconds.
    static let crossfadeDuration: TimeInterval = 0.2
    /// The draw-on of a check that has just appeared: 180 ms, once the crossfade that
    /// brought it in is over: the crossfade first, then the check.
    static let drawOn = Animation.easeOut(duration: 0.18).delay(crossfadeDuration)

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / CheckMark.unitSize
        let origin = CGPoint(
            x: rect.midX - CheckMark.unitSize * scale / 2,
            y: rect.midY - CheckMark.unitSize * scale / 2
        )
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }

        var check = Path()
        check.move(to: point(2.5, 6.4))
        check.addLine(to: point(4.8, 8.7))
        check.addLine(to: point(9.5, 3.5))
        return check
    }

    /// The stroke for a check drawn `size` points square: 1.6 units of the 12-unit square,
    /// with round caps and joins.
    static func strokeStyle(size: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: 1.6 * size / unitSize, lineCap: .round, lineJoin: .round)
    }
}
