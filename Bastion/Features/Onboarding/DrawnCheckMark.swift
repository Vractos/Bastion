import SwiftUI

/// The onboarding check in a colour, at a size: drawn at once where it is on screen from the
/// start, and drawn on (`CheckMark.drawOn`, 180 ms after the 200 ms crossfade that brings it
/// in) where it appears because something changed while the person watched. With Reduce
/// Motion it is always drawn at once.
struct DrawnCheckMark: View {
    private let size: CGFloat
    private let color: Color

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// How much of the check is drawn, from 0 to 1.
    @State private var drawn: CGFloat

    /// - Parameter drawsOn: `true` for a check that has just appeared (the row or panel it is
    ///   in was already on screen), `false` for one that is there from the start.
    init(size: CGFloat, color: Color, drawsOn: Bool) {
        self.size = size
        self.color = color
        _drawn = State(initialValue: drawsOn ? 0 : 1)
    }

    var body: some View {
        CheckMark()
            .trim(from: 0, to: drawn)
            .stroke(color, style: CheckMark.strokeStyle(size: size))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
            .onAppear {
                guard drawn < 1 else {
                    return
                }
                if reducesMotion {
                    drawn = 1
                } else {
                    withAnimation(CheckMark.drawOn) {
                        drawn = 1
                    }
                }
            }
    }
}
