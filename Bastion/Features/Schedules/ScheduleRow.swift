import BastionCore
import BastionWording
import SwiftUI

/// One schedule: its name and lists, its days and hours over a line of the day, what it is
/// doing now, and the way to edit it. A schedule with an edit or a deletion waiting out the
/// cooldown says so, and can be kept as it is.
struct ScheduleRow: View {
    let schedule: Schedule
    let lists: [BlockList]
    let isActive: Bool
    let moment: WeekMoment
    /// A shortening or the deletion of this schedule that is waiting, if any.
    let pendingChange: PendingChangeStatus?
    /// The last row also closes the list with a hairline under it.
    let isLast: Bool
    /// `ScheduleText.statusColumnWidth`, worked out once for all the rows.
    let statusWidth: CGFloat
    let edit: () -> Void
    let keep: (PendingChangeStatus) -> Void

    private var definition: ScheduleDefinition { schedule.definition }

    var body: some View {
        HairlineRow(isLast: isLast) {
            content
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text(definition.name)
                    .typeScale(.headline, weight: .medium)
                    .foregroundStyle(Color.bastionText)
                Text(ScheduleText.listNames(of: definition, in: lists))
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(width: 200, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                Text(ScheduleText.daysAndHours(of: definition))
                    .typeScale(.body)
                    .monospacedDigit()
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                ScheduleDayBar(definition: definition, isActive: isActive)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // One width for every row, so the lines of the day end at the same place.
            status
                .frame(width: statusWidth, alignment: .trailing)
            KeepOrEditButton(name: definition.name, pendingChange: pendingChange, edit: edit, keep: keep)
                .buttonStyle(.plain)
                .frame(width: 32, alignment: .trailing)
        }
    }

    @ViewBuilder private var status: some View {
        if let pendingChange {
            PendingWaitLabel { now in
                ScheduleText.pending(pendingChange, of: definition, in: WordingContext(now: now))
            }
        } else if isActive {
            HStack(spacing: 6) {
                Circle()
                    .fill(.bastionAccent)
                    .frame(width: 6, height: 6)
                Text(ScheduleText.activeUntil(of: definition))
                    .typeScale(.caption, weight: .medium)
                    .foregroundStyle(.bastionAccent)
                    .lineLimit(1)
            }
        } else {
            Text(ScheduleText.startsNext(of: definition, from: moment))
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextSecondary)
                .lineLimit(1)
        }
    }
}
