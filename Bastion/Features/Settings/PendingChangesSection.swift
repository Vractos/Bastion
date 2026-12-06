import BastionCore
import BastionWording
import SwiftUI

/// The queue of changes that block less and are waiting out the cooldown. Each can be
/// cancelled, which is instant.
struct PendingChangesSection: View {
    let pendingChanges: [PendingChangeStatus]
    let lists: [BlockList]
    let schedules: [Schedule]
    let limits: [DailyLimit]

    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Pending changes")
            queue
            Text("Changes that block less wait here first. Cancelling one is instant.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }

    /// Every row has a hairline above it, and one more closes the queue.
    private var queue: some View {
        VStack(alignment: .leading, spacing: 0) {
            if pendingChanges.isEmpty {
                Hairline()
                emptyRow
            }
            ForEach(pendingChanges) { pending in
                Hairline()
                PendingChangeRow(
                    title: pending.change.summary(lists: lists, schedules: schedules, limits: limits),
                    detail: { now in TakesEffectText.text(for: pending, in: WordingContext(now: now)) }
                ) {
                    model.cancel(pending)
                }
            }
            Hairline()
        }
    }

    private var emptyRow: some View {
        Text("Nothing is waiting.")
            .typeScale(.body)
            .foregroundStyle(Color.bastionTextSecondary)
            .padding(.vertical, 12)
    }
}
