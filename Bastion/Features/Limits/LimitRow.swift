import BastionCore
import BastionWording
import SwiftUI

/// One daily limit: its name and what it covers, today's usage as a line and in minutes or
/// opens, what it is doing now, and the way to edit it. A limit with a raise or a deletion
/// waiting out the cooldown says so, and can be kept as it is. An opens limit whose open can
/// start now offers the button that starts it.
struct LimitRow: View {
    let status: LimitStatus
    /// Every list, to say how many sites share a list limit.
    let lists: [BlockList]
    let isUsageMeasured: Bool
    /// A loosening edit or the deletion of this limit that is waiting, if any.
    let pendingChange: PendingChangeStatus?
    /// The last row also closes the list with a hairline under it.
    let isLast: Bool
    /// `LimitText.statusColumnWidth`, worked out once for all the rows.
    let statusWidth: CGFloat
    /// That it shares sites with another opens limit (`LimitText.overlap`), or `nil`.
    let overlap: String?
    let edit: () -> Void
    let keep: (PendingChangeStatus) -> Void

    @Environment(AppModel.self) private var model

    private var definition: LimitDefinition { status.limit.definition }

    var body: some View {
        HairlineRow(isLast: isLast) {
            VStack(alignment: .leading, spacing: 8) {
                content
                if let overlap {
                    Text(overlap)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextSecondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .help(overlap)
                }
            }
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text(definition.name)
                    .typeScale(.headline, weight: .medium)
                    .foregroundStyle(Color.bastionText)
                Text(LimitText.rowCaption(of: definition, in: lists))
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(width: 200, alignment: .leading)

            UsageBar(fraction: status.usedFraction)
                .frame(maxWidth: .infinity)

            if let minutesEach = openMinutesEach {
                Button(LimitText.openButtonTitle(minutesEach: minutesEach)) {
                    // A refusal becomes the window's alert; a second click while the first
                    // open starts is "already running", which the model does not report.
                    Task { await model.perform(.startOpen(limitID: status.id)) }
                }
                .buttonStyle(OutlinedPillButtonStyle())
                // The usage line gives way, never the title.
                .fixedSize()
                .accessibilityLabel(
                    LimitText.openButtonAccessibilityLabel(name: definition.name, minutesEach: minutesEach)
                )
            }

            // One width for every row, so the usage lines end at the same place.
            VStack(alignment: .trailing, spacing: 2) {
                Text(LimitText.usage(of: status))
                    .typeScale(.body, weight: .medium)
                    .monospacedDigit()
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                state
            }
            .frame(width: statusWidth, alignment: .trailing)
            KeepOrEditButton(name: definition.name, pendingChange: pendingChange, edit: edit, keep: keep)
                .buttonStyle(.plain)
                .frame(width: 32, alignment: .trailing)
        }
    }

    /// The minutes each open lasts, when an open can start now, or `nil` for no button.
    ///
    /// Gotcha: whether it can is `OpenAvailability`, the rule the daemon's `startOpen` and the
    /// shield ask, over every site of the limit; never a test of the row's own.
    private var openMinutesEach: Int? {
        // A limit a pass lifted blocks nothing today: an open would add nothing.
        guard case .opens(_, let minutesEach, _) = definition.allowance, !status.isLiftedByPass else {
            return nil
        }
        let availability = OpenAvailability.of(status, lists: lists, activeBlocks: model.activeBlocks)
        return availability == .available ? minutesEach : nil
    }

    @ViewBuilder private var state: some View {
        if let pendingChange {
            PendingWaitLabel { now in
                LimitText.pending(pendingChange, on: status.limit, in: WordingContext(now: now))
            }
        } else if OpenAvailability.of(status).endTime != nil {
            // An open that runs counts down, so it is worded again every second; every other
            // state only changes with the daemon's status.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                stateText(in: WordingContext(now: context.date))
            }
        } else {
            stateText(in: .current)
        }
    }

    private func stateText(in context: WordingContext) -> some View {
        Text(LimitText.state(of: status, isUsageMeasured: isUsageMeasured, in: context))
            .typeScale(.caption)
            // A pass is session state, so its line takes the accent.
            .foregroundStyle(status.isLiftedByPass ? AnyShapeStyle(.bastionAccent) : AnyShapeStyle(Color.bastionTextSecondary))
            .lineLimit(1)
    }
}
