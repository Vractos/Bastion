import BastionCore
import BastionWording
import SwiftUI

/// The Limits screen: how much of today's minutes is used, then every daily limit with its
/// usage drawn as a line.
struct LimitsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(TabWatcher.self) private var tabWatcher
    @State private var editorSubject: EditorSubject<DailyLimit>?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LimitsSummary(
                limits: model.limits, isUsageMeasured: model.isUsageMeasured,
                hasBrowserProblem: !tabWatcher.status.problems.isEmpty
            )
                .padding(.bottom, 28)
            // The rows scroll, because nothing limits how many limits there are short of
            // the daemon's own maximum.
            RowsScrollView {
                // Gotcha: worked out once here and not in each row. This body runs every
                // second while a limit is in use, and the width formats a time to measure it.
                let statusWidth = LimitText.statusColumnWidth
                // For the same reason: every pair of opens limits is compared.
                let overlaps = OpensOverlap.all(among: model.dailyLimits, lists: model.lists)
                ForEach(model.limits) { status in
                    row(for: status, statusWidth: statusWidth, overlap: overlaps[status.id])
                }
            }
            Text(footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                // Gotcha: no `fixedSize` here, for the reason given in `SchedulesScreen`.
                .padding(.top, 16)
        }
        .toolbar {
            NewItemToolbarItem("New limit", help: "Create a daily limit") { editorSubject = .new }
        }
        .sheet(item: $editorSubject) { subject in
            LimitEditor(
                subject: subject, lists: model.lists, limits: model.dailyLimits,
                looseningCooldown: model.cooldowns.loosening
            )
                .environment(model)
        }
    }

    private func row(for status: LimitStatus, statusWidth: CGFloat, overlap: OpensOverlap?) -> some View {
        LimitRow(
            status: status,
            lists: model.lists,
            isUsageMeasured: model.isUsageMeasured,
            // Only an edit that blocks less, or the deletion of a limit, is ever queued.
            pendingChange: model.pendingChange(about: .limit(limitID: status.id)),
            isLast: status.id == model.limits.last?.id,
            statusWidth: statusWidth,
            overlap: overlap.map { LimitText.overlap($0) },
            edit: { editorSubject = .existing(status.limit) },
            keep: { model.cancel($0) }
        )
    }

    private var footnote: String {
        CooldownText.limitsFootnote(looseningCooldown: model.cooldowns.loosening)
    }
}
