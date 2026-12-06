import BastionCore
import SwiftUI

/// The Welcome step's mark, 112 pt, which builds itself once: the arch draws itself from the
/// left sill up and over, the door rises from the sill in the accent and closes the gate,
/// and a soft accent glow comes up behind the door as it lands.
///
/// Timeline, in seconds from the start: the arch 0 to 0.7 (ease-out), the door 0.55 to 1.0
/// (a spring with no bounce, starting just before the arch is done so the two read as one
/// gesture), the glow 0.9 to 1.3 (a fade, no movement). The Welcome step times its name,
/// line and button against the same clock.
///
/// The view is 112 × 112 for layout; the 200 pt glow spills over its edges without taking
/// space, centred on the door.
///
/// Gotcha: driven by a `TimelineView` that reads one `KeyframeTimeline`, and not by a
/// `KeyframeAnimator`, so that a frozen moment for the preview renderer is drawn by the very
/// same curves (`frame(at:)`), and so that skipping to the end is a plain value instead of a
/// running animation to stop.
struct GateAnimation: View {
    /// One moment of the intro, each part from 0 (not there) to 1 (at rest).
    nonisolated struct Frame: Equatable, Sendable {
        /// How much of the arch is drawn, along its centre line from the left sill.
        var arch: Double
        /// How far the door has risen from the sill.
        var door: Double
        /// How strong the glow behind the door is.
        var glow: Double

        static let start = Frame(arch: 0, door: 0, glow: 0)
        static let rest = Frame(arch: 1, door: 1, glow: 1)
    }

    /// The side of the mark, in points.
    static let side: CGFloat = 112
    /// How long the intro runs, in seconds: until the glow is at full strength.
    static var duration: Double {
        timeline.duration
    }

    private static let glowSide: CGFloat = 200
    /// The square the arch's stroke is measured in.
    private static let bounds = CGRect(
        origin: .zero, size: CGSize(width: GateAnimation.side, height: GateAnimation.side)
    )

    /// A gentle ease-out for the line that draws itself: quick off the left sill, slowing
    /// down the right leg. Gotcha: not a stronger curve. A cubic ease-out had the arch 99 %
    /// drawn when the door starts at 0.55 s, so the two played one after the other; this one
    /// still has the end of the right leg to draw, and they overlap.
    private static let archCurve = UnitCurve.easeOut

    /// The whole intro. Each track holds its part at 0 until it starts.
    private static let timeline = KeyframeTimeline(initialValue: Frame.start) {
        KeyframeTrack(\.arch) {
            LinearKeyframe(1, duration: 0.7, timingCurve: GateAnimation.archCurve)
        }
        KeyframeTrack(\.door) {
            LinearKeyframe(0, duration: 0.55)
            // Critically damped and settled (to 0.1 %) within its 0.45 s, so the door never
            // overshoots the arch and the track ends at rest.
            SpringKeyframe(1, duration: 0.45, spring: Spring(settlingDuration: 0.45, dampingRatio: 1))
        }
        KeyframeTrack(\.glow) {
            LinearKeyframe(0, duration: 0.9)
            LinearKeyframe(1, duration: 0.4, timingCurve: .easeOut)
        }
    }

    private let frozenTime: Double?
    private let skipsToEnd: Bool

    /// When the intro started playing; `nil` until the view has appeared.
    @State private var startDate: Date?
    /// Set once the intro has run its course, so the timeline stops asking for frames.
    @State private var hasFinished = false

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.bastionAccent) private var accent

    /// - Parameters:
    ///   - time: `nil` plays the animation once on appear; a value draws that moment
    ///     (seconds from the start), for the preview renderer. A frozen mark never plays.
    ///   - skipsToEnd: An init flag, not a binding: pass `true` to draw the mark at rest at
    ///     once, without animating there. The Welcome step sets it when Return or a click on
    ///     Get started skips the intro, and when Back returns to the Welcome, which shows
    ///     the mark at rest instead of replaying it. Once `true`, keep it `true`.
    init(frozenAt time: Double? = nil, skipsToEnd: Bool = false) {
        frozenTime = time
        self.skipsToEnd = skipsToEnd
    }

    /// The intro at a moment, in seconds from its start. Before 0 nothing is drawn yet; from
    /// `duration` on, the mark is at rest.
    static func frame(at time: Double) -> Frame {
        guard time < timeline.duration else {
            return .rest
        }
        return timeline.value(time: max(0, time))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: isStill)) { context in
            drawing(of: frame(on: context.date))
        }
        .frame(width: GateAnimation.side, height: GateAnimation.side)
        // Gotcha: the Welcome step skips the intro in the same transaction that pushes it
        // away, usually inside `withAnimation`. Without this, that animation would carry the
        // arch and the door to rest instead of putting them there at once.
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
        .task {
            await play()
        }
    }

    /// Nothing moves: a frozen moment, the mark at rest, or Reduce Motion (the finished
    /// mark at once).
    private var isStill: Bool {
        frozenTime != nil || skipsToEnd || reducesMotion || hasFinished
    }

    private func frame(on date: Date) -> Frame {
        if let frozenTime {
            return GateAnimation.frame(at: frozenTime)
        }
        if skipsToEnd || reducesMotion || hasFinished {
            return .rest
        }
        guard let startDate else {
            return .start
        }
        return GateAnimation.frame(at: date.timeIntervalSince(startDate))
    }

    /// Starts the clock, then marks the intro finished once it has run. When the view comes
    /// back before the end (its task restarts), the clock keeps its first start, so the
    /// intro never plays twice.
    private func play() async {
        guard frozenTime == nil, !skipsToEnd, !reducesMotion, !hasFinished else {
            return
        }
        let start = startDate ?? .now
        startDate = start
        let remaining = GateAnimation.duration - Date.now.timeIntervalSince(start)
        if remaining > 0 {
            do {
                try await Task.sleep(for: .seconds(remaining))
            } catch {
                // Only cancellation ends the sleep early: the view went away, nothing to finish.
                return
            }
        }
        hasFinished = true
    }

    private func drawing(of frame: Frame) -> some View {
        ZStack {
            ClosedGateArch()
                .trim(from: 0, to: frame.arch)
                .stroke(Color.bastionText, style: ClosedGateArch.strokeStyle(in: GateAnimation.bounds))
            ClosedGateDoor()
                .fill(accent.fill)
                .mask(alignment: .bottom) {
                    Rectangle()
                        .frame(height: GateAnimation.doorRevealHeight(frame.door))
                }
        }
        .background {
            glow
                .opacity(frame.glow)
        }
    }

    /// The glow: the accent at 22 % in the middle, gone at 65 % of the way to the corners of
    /// its 200 pt square (CSS's `radial-gradient(circle farthest-corner …)`).
    private var glow: some View {
        RadialGradient(
            stops: [
                .init(color: accent.fill.opacity(0.22), location: 0),
                // Gotcha: the accent at 0 %, not `.clear`, which is black at 0 % and greys
                // the middle of the fade.
                .init(color: accent.fill.opacity(0), location: 0.65),
            ],
            center: .center, startRadius: 0, endRadius: GateAnimation.glowSide / 2 * CGFloat(2).squareRoot()
        )
        .frame(width: GateAnimation.glowSide, height: GateAnimation.glowSide)
        .offset(y: GateAnimation.glowOffset)
        .allowsHitTesting(false)
    }

    /// How far below the middle of the mark the glow's centre sits: on the middle of the
    /// door, 6 units below the middle of the 48-unit square.
    private static var glowOffset: CGFloat {
        let doorMiddle = (ClosedGateDoor.sillY + ClosedGateDoor.topY) / 2
        return (doorMiddle - ClosedGateMark.unitSize / 2) * ClosedGateMark.scale(in: bounds)
    }

    /// The height of the mask that shows the door, measured up from the bottom of the mark:
    /// the strip under the sill, where there is no door, and the part of the door that has
    /// risen so far.
    private static func doorRevealHeight(_ risen: Double) -> CGFloat {
        let underSill = ClosedGateMark.unitSize - ClosedGateDoor.sillY
        let doorHeight = ClosedGateDoor.sillY - ClosedGateDoor.topY
        return max(0, underSill + doorHeight * CGFloat(risen)) * ClosedGateMark.scale(in: bounds)
    }
}
