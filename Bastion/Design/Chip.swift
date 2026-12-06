import SwiftUI

extension View {
    /// The pill of a chip that can be chosen (a list, a weekday): filled when chosen, a
    /// hairline outline when not, and the whole capsule a hit target. Padding and frame are
    /// the caller's.
    func chip(isChosen: Bool) -> some View {
        background(isChosen ? Color.bastionSurfaceSelected : Color.clear, in: .capsule)
            .overlay(Capsule().strokeBorder(isChosen ? Color.bastionSurfaceSelected : Color.bastionBorder))
            .contentShape(.capsule)
    }

    /// The pill of a chip that adds something ("+ Site"): a dashed outline on nothing, so it
    /// reads as an action and not as one more thing to choose. Padding and frame are the
    /// caller's.
    ///
    /// The outline is 1 pt wide and dashed, 3 on and 3 off.
    func addChip() -> some View {
        overlay(Capsule().strokeBorder(Color.bastionTextTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            .contentShape(.capsule)
    }
}
