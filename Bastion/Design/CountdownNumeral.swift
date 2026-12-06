import BastionWording
import SwiftUI

/// The large time on the Now screen: 88 pt while choosing a duration, 144 pt while a session
/// runs. From an hour up it reads `1:17` with the seconds small beside it.
///
/// Gotcha: in a browser layout the line is 34 pt taller when the small seconds are there
/// (182 instead of 148), a side effect of how a browser lays out the smaller text, not a
/// chosen value.
/// Here the line is the same height in both cases, so nothing moves when a countdown passes
/// the one-hour mark.
struct CountdownNumeral: View {
    let seconds: Double
    let size: CGFloat
    /// The height of the line the numeral is set in (92 for 88 pt, 148 for 144 pt).
    let lineHeight: CGFloat
    /// A running countdown (the time left) rather than a chosen duration: VoiceOver hears
    /// "left" after it, and that it changes every second.
    var isTimeLeft = false

    var body: some View {
        let parts = DurationText.numeralParts(forSeconds: seconds)
        text(for: parts)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .numeralLine(height: lineHeight, fontSize: size)
            .offset(x: opticalOffset(for: parts.main))
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(isTimeLeft ? .updatesFrequently : [])
    }

    private var accessibilityText: String {
        let words = DurationText.spokenText(forSeconds: seconds)
        return isTimeLeft ? "\(words) left" : words
    }

    private func text(for parts: (main: String, smallSeconds: String?)) -> Text {
        let main = Text(parts.main)
            .font(.countdown(size: size))
            .tracking(-0.03 * size)
            .foregroundStyle(Color.bastionText)
        guard let smallSeconds = parts.smallSeconds else {
            return main
        }
        let small = Text(" \(smallSeconds)")
            .font(.countdown(size: size / 3))
            .foregroundStyle(Color.bastionTextSecondary)
        return Text("\(main)\(small)")
    }

    /// Gotcha: a fixed-width digit has empty space on both sides, so the numeral would look
    /// indented next to the label above it. It is shifted left until the ink of the
    /// first digit sits on the margin: 7 pt at 144 pt, and 17 pt when that digit is a "1",
    /// which is the narrowest. An offset, so the layout width stays the same.
    private func opticalOffset(for text: String) -> CGFloat {
        let shiftAtCountdownSize: CGFloat = text.hasPrefix("1") ? 17 : 7
        return -(shiftAtCountdownSize * size / 144).rounded()
    }
}
