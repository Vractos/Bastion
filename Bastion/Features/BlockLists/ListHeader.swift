import BastionCore
import BastionWording
import SwiftUI

/// The title row of the open list: its name, how many sites it has and what uses it, and the
/// list's "…" menu. While the list is being renamed the name is a field; while its deletion
/// waits, the row says when it goes, with Keep, and the counts move to a line under it.
struct ListHeader: View {
    let title: String
    /// `6 sites · used by Work hours`.
    let summary: String
    /// `nil` for the Always-on list, which has no menu and cannot be renamed.
    let list: BlockList?
    let pendingDeletion: PendingChangeStatus?
    let isRenaming: Bool
    let lists: [BlockList]
    let actions: ListActions
    /// What the rename field starts with instead of the list's name. `nil` in the app; the
    /// preview renderer draws the refused names with it.
    var initialRenameText: String?

    var body: some View {
        if pendingDeletion != nil {
            VStack(alignment: .leading, spacing: 6) {
                titleRow
                // Wraps rather than cutting off "until then" when many schedules use the list.
                Text("\(summary). It keeps blocking until then.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
        } else {
            titleRow
        }
    }

    @ViewBuilder private var titleRow: some View {
        if isRenaming, let list {
            ListNameEditor(list: list, lists: lists, initialName: initialRenameText) { actions.endRenaming(list.id) }
        } else {
            HStack(spacing: 12) {
                Text(title)
                    .typeScale(.title, weight: .semibold)
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // A double-click on the title renames, as in Finder.
                    .onTapGesture(count: 2) {
                        if let list {
                            actions.startRenaming(list.id)
                        }
                    }
                if let pendingDeletion {
                    pendingLabel(pendingDeletion)
                } else {
                    Text(summary)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                if let list {
                    ListMenuButton(list: list, pendingDeletion: pendingDeletion, actions: actions)
                }
            }
            .frame(minHeight: 24)
        }
    }

    private func pendingLabel(_ pending: PendingChangeStatus) -> some View {
        HStack(spacing: 16) {
            PendingWaitLabel { now in PendingText.listDeletion(pending, in: WordingContext(now: now)) }
            CaptionTextButton("Keep", weight: .medium, color: .bastionText) { actions.keep(pending) }
                .accessibilityLabel("Keep \(title)")
        }
        .layoutPriority(1)
    }
}
