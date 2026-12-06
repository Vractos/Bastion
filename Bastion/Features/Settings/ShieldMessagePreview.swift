import SwiftUI

/// A small drawing of a session shield with the chosen message at its foot, so the person
/// sees where it goes and how two lines cut it off. Bars stand in for the page's words; the
/// countdown, the accent line and the message are drawn as the page has them.
struct ShieldMessagePreview: View {
    /// The sentence as the shield shows it, without quotes; `nil` for no message.
    let message: String?

    var body: some View {
        VStack(spacing: 6) {
            card
            Text("Preview")
                .font(.system(size: 11))
                .lineHeight(.exact(points: 14))
                .foregroundStyle(Color.bastionTextTertiary)
        }
        .frame(width: 156)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message.map { "Preview of a shield with “\($0)”" } ?? "Preview of a shield with no message")
    }

    /// The page's three parts, spread over the card as the page spreads them over the window.
    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 0)
            countdownBlock
            Spacer(minLength: 0)
            foot
        }
        // 11 and 13: 10 and 12 inside the 1 pt border.
        .padding(.vertical, 11)
        .padding(.horizontal, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 120)
        .background(Color.bastionShieldThumbnail, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.bastionBorder))
    }

    private var header: some View {
        HStack(spacing: 4) {
            ClosedGateMark()
                .fill(Color.bastionTextTertiary)
                .frame(width: 7, height: 7)
            bar(Color.bastionTextTertiary, width: 20, height: 3, opacity: 0.6)
        }
    }

    private var countdownBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            bar(.bastionAccent, width: 30, height: 3)
            bar(Color.bastionText, width: 78, height: 4, opacity: 0.85)
            Text("37:42")
                .font(.countdown(size: 26))
                .tracking(-0.78)
                .foregroundStyle(Color.bastionText)
                .numeralLine(height: 28, fontSize: 26)
            bar(Color.bastionTextSecondary, width: 96, height: 3, opacity: 0.5)
        }
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let message {
                Text("“\(message)”")
                    .font(.system(size: 8))
                    // Gotcha: at 8 pt the system font spaces its letters wider than
                    // SF Pro Text in a browser (measured: 131 against 124 pt for the first
                    // preset), so the one-line preset took two lines. 0.2 pt less per
                    // letter matches the browser.
                    .tracking(-0.2)
                    .lineHeight(.exact(points: 10))
                    .lineLimit(2)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            bar(Color.bastionTextTertiary, width: 90, height: 2, opacity: 0.5)
        }
    }

    private func bar(_ style: some ShapeStyle, width: CGFloat, height: CGFloat, opacity: Double = 1) -> some View {
        Capsule()
            .fill(style)
            .opacity(opacity)
            .frame(width: width, height: height)
    }
}
