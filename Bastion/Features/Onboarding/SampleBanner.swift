import BastionCore
import SwiftUI

/// A picture of one of Bastion's banners, for the Notifications step: the app's mark on its
/// tile, "Focus session ended" and one line, on a glass-like card 360 pt wide. It shows what
/// is being allowed; it is not a real notification.
struct SampleBanner: View {
    /// The card: the panel colour at 90 %. Gotcha: its own pair, not
    /// `bastionGlass`, which exists only in Debug builds for the preview renderer.
    private static let fill = Color(dark: 0x2B2926, darkAlpha: 0.9, light: 0xF2F0EC, lightAlpha: 0.9)
    private static let shadow = Color(dark: 0x000000, darkAlpha: 0.4, light: 0x1B1A18, lightAlpha: 0.12)

    @Environment(\.bastionAccent) private var accent

    var body: some View {
        HStack(spacing: 12) {
            appTile
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Focus session ended")
                        .typeScale(.body, weight: .semibold)
                        .foregroundStyle(Color.bastionText)
                    Spacer(minLength: 8)
                    Text("now")
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
                Text("Social and Video are open again.")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
        }
        // 12 and 14, plus the 1 pt edge, which is an overlay and takes no room.
        .padding(.vertical, 13)
        .padding(.horizontal, 15)
        .frame(width: 360)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18)
            ZStack {
                // Outside the card only: the fill is 90 % opaque.
                shape.outsideShadow(color: SampleBanner.shadow, radius: 15, y: 10)
                shape.fill(SampleBanner.fill)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.bastionGlassEdge, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("A sample banner: Focus session ended. Social and Video are open again.")
    }

    /// The 36 pt tile with the mark: the arch in the text colour, the door in the accent.
    private var appTile: some View {
        ZStack {
            ClosedGateMark()
                .fill(Color.bastionText)
            ClosedGateDoor()
                .fill(accent.fill)
        }
        .frame(width: 24, height: 24)
        .frame(width: 36, height: 36)
        .background(Color.bastionSurface, in: .rect(cornerRadius: 9))
        .accessibilityHidden(true)
    }
}
