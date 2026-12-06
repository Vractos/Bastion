import SwiftUI

/// The top line of the panel while no session runs: the mark and the name, and whether
/// Bastion is doing its job.
struct MenuBarBrandHeader: View {
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ClosedGateMark()
                .fill(Color.bastionTextSecondary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text("Bastion")
                .typeScale(.body, weight: .semibold)
                .foregroundStyle(Color.bastionText)
            Spacer(minLength: 8)
            ProtectionSummaryText(quietColor: .bastionTextSecondary)
        }
    }
}
