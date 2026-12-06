import SwiftUI

/// The small capitalised label above a block of content ("FOCUS SESSION", "ALWAYS BLOCKED"),
/// 11 pt in a 14 pt line.
struct SectionLabel: View {
    enum Emphasis {
        /// Medium weight in the tertiary text colour: every label but one.
        case quiet
        /// Semibold in the accent: session state ("LOCKED SESSION").
        case sessionState
    }

    private let text: String
    private let emphasis: Emphasis

    @Environment(\.bastionAccent) private var accent

    init(_ text: String, emphasis: Emphasis = .quiet) {
        self.text = text
        self.emphasis = emphasis
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: emphasis == .quiet ? .medium : .semibold))
            .lineHeight(.exact(points: 14))
            .textCase(.uppercase)
            .tracking(0.66)
            .foregroundStyle(emphasis == .quiet ? Color.bastionTextTertiary : accent.foreground)
            // A heading, so VoiceOver can move through a screen section by section.
            .accessibilityAddTraits(.isHeader)
    }
}
