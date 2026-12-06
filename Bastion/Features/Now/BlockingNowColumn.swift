import BastionCore
import BastionWording
import SwiftUI

/// The status column while a session runs: how much is blocked in total, then one row for
/// each of the session's lists, one for its sites of its own, one for each open schedule and
/// one for what is always on.
struct BlockingNowColumn: View {
    let sessionLists: [BlockList]
    /// The session's sites of its own, beside its lists.
    let sessionRules: [DomainRule]
    let activeSchedules: [Schedule]
    /// How many different sites are blocked right now, as the daemon counts them.
    let blockedRuleCount: Int
    /// Every list, to name and count what the schedules block.
    let lists: [BlockList]
    let alwaysOnRules: [DomainRule]
    let isAdultPresetEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StatusColumnHeader(label: "Blocking now", headline: total)
            VStack(spacing: 0) {
                ForEach(sessionLists) { list in
                    BlockingNowRow(
                        name: list.name, trailing: SiteCountText.text(list.rules.count),
                        detail: SiteCountText.names(of: list.rules)
                    )
                }
                if !sessionRules.isEmpty {
                    BlockingNowRow(
                        name: "Extra sites", trailing: SiteCountText.text(sessionRules.count),
                        detail: SiteCountText.names(of: sessionRules)
                    )
                }
                // A schedule's own sites are in its detail line (`ScheduleText.listNames`).
                ForEach(activeSchedules) { schedule in
                    BlockingNowRow(
                        name: schedule.definition.name, trailing: "Schedule",
                        detail: ScheduleText.listNames(of: schedule.definition, in: lists)
                    )
                }
                if showsAlwaysOnRow {
                    BlockingNowRow(
                        name: RuleLocation.alwaysOnListName, trailing: SiteCountText.text(alwaysOnRules.count),
                        detail: alwaysOnDetail
                    )
                }
            }
        }
    }

    private var total: String {
        SiteCountText.text(blockedRuleCount, withAdultContent: isAdultPresetEnabled)
    }

    private var showsAlwaysOnRow: Bool {
        StatusSnapshot.hasPermanentBlocks(alwaysOnRules: alwaysOnRules, isAdultPresetEnabled: isAdultPresetEnabled)
    }

    private var alwaysOnDetail: String {
        isAdultPresetEnabled ? "Includes the Adult content preset" : SiteCountText.names(of: alwaysOnRules)
    }
}
