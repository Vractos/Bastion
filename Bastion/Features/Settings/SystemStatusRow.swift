import SwiftUI

/// One piece of the system: its name, a line saying how it is, and a check mark or a
/// warning sign. Neutral colours in both cases; the accent is not for problems.
struct SystemStatusRow: View {
    enum Condition {
        case well
        case problem
        /// Neither: the row shows no mark.
        case notChecked
    }

    let title: String
    let detail: String
    let condition: Condition

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .typeScale(.body, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                    Text(detail)
                        .typeScale(.caption)
                        .foregroundStyle(condition == .problem ? Color.bastionTextSecondary : Color.bastionTextTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                mark
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder private var mark: some View {
        switch condition {
        case .well:
            LineIcon(.check)
                .sized()
                .foregroundStyle(Color.bastionTextSecondary)
                .accessibilityLabel("Working")
        case .problem:
            WarningMark()
                .frame(width: 14, height: 14)
                .accessibilityLabel("Needs attention")
        case .notChecked:
            EmptyView()
        }
    }
}
