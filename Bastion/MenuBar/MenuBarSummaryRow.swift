import SwiftUI

/// A quiet title on the left and what it amounts to on the right ("Always blocked",
/// "12 sites + Adult content"). The value gives way when the two do not fit.
struct MenuBarSummaryRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextSecondary)
                .fixedSize()
            Text(value)
                .typeScale(.caption, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
