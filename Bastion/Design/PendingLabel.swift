import SwiftUI

/// Something waiting out the cooldown: a small clock and a short text, in the accent.
struct PendingLabel: View {
    private let text: String
    private let spacing: CGFloat

    /// `spacing` is 6 everywhere but in a list's row in the Lists column, where it
    /// is 5.
    init(_ text: String, spacing: CGFloat = 6) {
        self.text = text
        self.spacing = spacing
    }

    var body: some View {
        HStack(spacing: spacing) {
            LineIcon(.smallClock)
                .sized()
            Text(text)
                .typeScale(.caption, weight: .medium)
                .lineLimit(1)
        }
        .foregroundStyle(.bastionAccent)
    }
}
