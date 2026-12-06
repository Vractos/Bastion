import SwiftUI

/// What the main window is made of: the window colour with a soft glow from its top-left
/// corner, behind the sidebar. The glow reaches 90 % of the window's width and 120 % of its
/// height and has faded into the window colour at 60 % of that.
struct WindowBackdrop: View {
    private static let glow = Gradient(stops: [
        Gradient.Stop(color: .bastionWindowGlow, location: 0),
        Gradient.Stop(color: .bastionWindow, location: 0.6),
    ])
    .colorSpace(.perceptual)

    var body: some View {
        GeometryReader { proxy in
            // Gotcha: an end radius of 1 is the full width and height of the rectangle the
            // gradient fills, so the rectangle is what gives the glow its two radii.
            Rectangle()
                .fill(.ellipticalGradient(
                    WindowBackdrop.glow, center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 1
                ))
                .frame(width: proxy.size.width * 0.9, height: proxy.size.height * 1.2)
        }
        .background(Color.bastionWindow)
        .clipped()
    }
}
