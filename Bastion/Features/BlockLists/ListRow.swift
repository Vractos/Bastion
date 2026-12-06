import BastionCore
import BastionWording
import SwiftUI

/// One list in the left column: its name and how many sites it holds. The open one sits on
/// a filled row. While the list's deletion waits, the clock and the time left stand in for
/// the count.
struct ListRow: View {
    let name: String
    let siteCount: Int
    var pendingDeletion: PendingChangeStatus?
    let isOpen: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Text(name)
                    .typeScale(.body, weight: isOpen ? .medium : .regular)
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(isOpen ? Color.bastionSurfaceSelected : Color.clear, in: .rect(cornerRadius: 6))
            .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    @ViewBuilder private var trailing: some View {
        if let pendingDeletion {
            PendingWaitLabel(
                spacing: 5,
                text: { now in PendingText.wait(of: pendingDeletion, in: WordingContext(now: now)) },
                spokenText: { now in PendingText.spokenListDeletion(pendingDeletion, in: WordingContext(now: now)) }
            )
        } else {
            Text(SiteCountText.text(siteCount))
                .typeScale(.caption)
                .foregroundStyle(isOpen ? Color.bastionTextSecondary : Color.bastionTextTertiary)
        }
    }
}
