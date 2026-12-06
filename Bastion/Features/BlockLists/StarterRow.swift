import BastionWording
import SwiftUI

/// One starter in the New list sheet's "Start from" column: its name and, for a starter with
/// sites, how many. The chosen one sits on a filled row, like the open list in the Lists
/// column.
struct StarterRow: View {
    let name: String
    /// `nil` for Empty, which shows no count.
    let siteCount: Int?
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                Text(name)
                    .typeScale(.body, weight: isChosen ? .medium : .regular)
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let siteCount {
                    Text(SiteCountText.text(siteCount))
                        .typeScale(.caption)
                        .foregroundStyle(isChosen ? Color.bastionTextSecondary : Color.bastionTextTertiary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(isChosen ? Color.bastionSurfaceSelected : Color.clear, in: .rect(cornerRadius: 6))
            .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
