import SwiftUI

/// A small "waiting" ring: a full circle in the border colour, and a quarter of it in the
/// secondary text colour turning around it at one turn every 0.9 s. On a 16-unit square: a
/// circle of radius 6 stroked 2 wide, and the arc `M8 2a6 6 0 0 1 6 6` (from the top to the
/// right, round caps) on it.
///
/// Onboarding uses it at 12 pt (a browser waiting for macOS) and 14 pt (the background
/// service, the guide panel). With Reduce Motion the arc stands still at the top right.
///
/// Gotcha: turned by a `TimelineView` from the clock, not by a `repeatForever` animation. A
/// repeating animation is carried into any other change of the view around it (a row that
/// moves, a step that pushes), and cannot be stopped cleanly when Reduce Motion turns on.
struct SpinnerRing: View {
    private static let unitSize: CGFloat = 16
    /// Seconds for one turn.
    private static let period: Double = 0.9

    /// The side of the ring, in points.
    private let size: CGFloat
    private let spins: Bool

    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// - Parameter spins: `false` only for the preview renderer (`Bastion/Previews`): a
    ///   turning ring would be drawn at whatever angle the clock gives, and no two renders
    ///   would match.
    init(size: CGFloat, spins: Bool = true) {
        self.size = size
        self.spins = spins
    }

    var body: some View {
        let isStill = !spins || reducesMotion
        TimelineView(.animation(minimumInterval: nil, paused: isStill)) { context in
            ring(turnedBy: isStill ? .zero : SpinnerRing.angle(at: context.date))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// How far the arc has turned at this moment, from the clock alone, so every ring on
    /// screen turns together.
    private static func angle(at date: Date) -> Angle {
        let turn = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        return .degrees(turn * 360)
    }

    private func ring(turnedBy angle: Angle) -> some View {
        let scale = size / SpinnerRing.unitSize
        let lineWidth = 2 * scale
        // A 12-unit frame puts the line on radius 6; its stroke reaches radius 7, inside the
        // 16-unit square.
        let diameter = 12 * scale
        return ZStack {
            Circle()
                .stroke(Color.bastionBorder, lineWidth: lineWidth)
            // A quarter of the circle from the top (12 o'clock) to the right (3 o'clock).
            // Gotcha: a circle's path starts at 3 o'clock, so the trim is turned back a
            // quarter.
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(Color.bastionTextSecondary, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .rotationEffect(angle)
        }
        .frame(width: diameter, height: diameter)
    }
}
