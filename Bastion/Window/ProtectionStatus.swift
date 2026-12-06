import SwiftUI

/// The sidebar footer: the mark, the name, and one line saying whether Bastion is doing its
/// job (`ProtectionSummaryText`).
struct ProtectionStatus: View {
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ClosedGateMark()
                .fill(Color.bastionTextSecondary)
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Bastion")
                    .typeScale(.caption, weight: .semibold)
                    .foregroundStyle(Color.bastionTextSecondary)
                ProtectionSummaryText()
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
