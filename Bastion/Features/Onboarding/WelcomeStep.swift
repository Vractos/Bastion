import SwiftUI

/// The Welcome: the mark builds itself (`GateAnimation`), then the name, one line and Get
/// started come up under it. Seen once, so it is given more time than the other steps.
///
/// Timeline, in seconds, on the same clock as the mark (lead: the mark, 0 to 1.3):
///
/// | Element     | Role    | Starts | Lasts | Motion                 | Relationship            |
/// |-------------|---------|--------|-------|------------------------|-------------------------|
/// | "Bastion"   | Support | 0.9    | 0.5   | fade, 8 pt rise, ease-out | as the door lands    |
/// | Line        | Support | 1.0    | 0.5   | fade, 6 pt rise, ease-out | overlaps the name    |
/// | Get started | Support | 1.15   | 0.4   | fade                   | clickable from 0        |
///
/// Return or a click on Get started puts everything at rest at once and moves on. With
/// Reduce Motion the mark is whole from the start, and the name, line and button fade in
/// together in 0.2 s.
struct WelcomeStep: View {
    /// When everything has come to rest: the end of the button's fade.
    static let restTime: Double = 1.55
    /// The Reduce Motion fade of the name, line and button.
    private static let reducedMotionFade: Double = 0.2

    private let frozenAt: Double?
    private let getStarted: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// When the intro started, set when the step appears; `nil` before.
    @State private var startDate: Date?
    /// Whether the intro is over or was skipped. Starts `true` when the Welcome comes back
    /// after Back, which shows it at rest instead of playing it again.
    @State private var isAtRest: Bool

    /// - Parameters:
    ///   - playsIntro: `false` shows the Welcome at rest from the start.
    ///   - frozenAt: For the preview renderer: the moment to draw, in seconds from the
    ///     start. A frozen Welcome never plays.
    ///   - getStarted: Moves on to the first step.
    init(playsIntro: Bool, frozenAt: Double? = nil, getStarted: @escaping () -> Void) {
        self.frozenAt = frozenAt
        self.getStarted = getStarted
        _isAtRest = State(initialValue: !playsIntro)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: isStill)) { context in
            content(at: time(at: context.date))
        }
        // Gotcha: a skip comes in the same update as the push to the next step, which is
        // animated. Without this the name, line and button would be carried to rest by the
        // push's spring instead of being put there; the push itself is applied outside.
        .transaction { $0.animation = nil }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 20)
        .onAppear {
            if startDate == nil {
                startDate = .now
            }
        }
        .task {
            guard frozenAt == nil, !isAtRest else {
                return
            }
            do {
                try await Task.sleep(for: .seconds(WelcomeStep.restTime))
            } catch {
                // The step went away first.
                return
            }
            isAtRest = true
        }
    }

    private func content(at time: Double) -> some View {
        let name = entrance(at: time, start: 0.9, duration: 0.5)
        let line = entrance(at: time, start: 1.0, duration: 0.5)
        let button = entrance(at: time, start: 1.15, duration: 0.4)
        return VStack(spacing: 0) {
            GateAnimation(frozenAt: frozenAt, skipsToEnd: isAtRest)
            Text("Bastion")
                // SF Pro at 56 pt is drawn with its Display cut; −0.03 em of tracking.
                .font(.system(size: 56, weight: .light))
                .tracking(-0.03 * 56)
                .foregroundStyle(Color.bastionText)
                // Gotcha: the font's own line (about 67 pt) centred in a 60 pt one, as
                // a web page lays out a line shorter than its font. An exact line height of
                // 60 keeps the glyphs at the top of the line instead and puts the name about
                // 5 pt too low.
                .frame(height: 60)
                .accessibilityAddTraits(.isHeader)
                .opacity(name)
                .offset(y: rise(8, at: name))
                .padding(.top, 28)
            Text("Block what pulls you away. Keep it blocked.")
                .typeScale(.headline)
                .foregroundStyle(Color.bastionTextSecondary)
                .opacity(line)
                .offset(y: rise(6, at: line))
                .padding(.top, 10)
            Button("Get started") {
                isAtRest = true
                getStarted()
            }
            .primaryGlassButton()
            .keyboardShortcut(.defaultAction)
            // Gotcha: a fixed 40 pt slot. The system's glass button is a little shorter, and
            // without the slot the whole centred group would sit too low.
            .frame(height: 40)
            // Gotcha: never quite 0. SwiftUI does not hit-test a view that is fully
            // transparent, and the button must take a click from the first frame.
            .opacity(max(button, 0.001))
            .padding(.top, 36)
        }
    }

    /// Nothing changes from frame to frame: frozen, at rest, or not started yet.
    private var isStill: Bool {
        frozenAt != nil || isAtRest || startDate == nil
    }

    /// Seconds into the intro at this moment.
    private func time(at date: Date) -> Double {
        if let frozenAt {
            return frozenAt
        }
        guard !isAtRest, let startDate else {
            return isAtRest ? WelcomeStep.restTime : 0
        }
        return date.timeIntervalSince(startDate)
    }

    /// How far an element has come in, from 0 (not there) to 1 (at rest), eased out. With
    /// Reduce Motion every element fades in together from the start.
    private func entrance(at time: Double, start: Double, duration: Double) -> Double {
        if reducesMotion {
            return min(max(time / WelcomeStep.reducedMotionFade, 0), 1)
        }
        let progress = min(max((time - start) / duration, 0), 1)
        return UnitCurve.easeOut.value(at: progress)
    }

    /// How far below its place an element still is, rising by `distance` as it comes in.
    /// Nothing rises with Reduce Motion.
    private func rise(_ distance: CGFloat, at progress: Double) -> CGFloat {
        reducesMotion ? 0 : distance * (1 - progress)
    }
}
