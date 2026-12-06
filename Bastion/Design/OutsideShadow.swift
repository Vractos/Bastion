import SwiftUI

extension Shape {
    /// The shape's drop shadow, outside the shape only, as a web page draws `box-shadow`.
    /// Put it behind a translucent fill of the same shape.
    ///
    /// Gotcha: SwiftUI's own `.shadow` falls under the shape as well, and a translucent card
    /// shows it through its fill, darker wherever something opaque on the card does not
    /// cover it (a card or a tile inside reads as having a halo).
    func outsideShadow(color: Color, radius: CGFloat, y: CGFloat) -> some View {
        fill(Color.black)
            .shadow(color: color, radius: radius, y: y)
            .mask {
                ZStack {
                    // Large enough to hold the whole shadow; the shape itself is cut out.
                    Rectangle()
                        .padding(-(2 * radius + abs(y)))
                    self.blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .allowsHitTesting(false)
    }
}
