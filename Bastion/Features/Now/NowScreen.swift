import BastionCore
import SwiftUI

/// The Now screen: start a session, or watch the running one count down. On the right, the
/// quiet column of what is blocked: always, or right now while a session runs.
struct NowScreen: View {
    @Environment(AppModel.self) private var model

    /// The lists chosen when the idle screen first appears. None in the app.
    var initiallyChosenListIDs: Set<UUID> = []
    /// The sites of its own added when the idle screen first appears. None in the app.
    var initiallyAddedRules: [DomainRule] = []
    /// What the idle screen's site field starts with. `nil`, the field closed, in the app.
    var initialSiteText: String?

    var body: some View {
        HStack(alignment: .top, spacing: 48) {
            sessionColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            statusColumnContent
                .statusColumn()
        }
    }

    @ViewBuilder private var sessionColumn: some View {
        if let session = model.session {
            RunningSessionView(session: session, cooldowns: model.cooldowns)
        } else {
            StartSessionView(
                lists: model.lists, cooldowns: model.cooldowns, initiallyChosen: initiallyChosenListIDs,
                initiallyAddedRules: initiallyAddedRules, initialSiteText: initialSiteText
            )
        }
    }

    @ViewBuilder private var statusColumnContent: some View {
        if let session = model.session {
            BlockingNowColumn(
                sessionLists: session.lists,
                sessionRules: session.rules,
                activeSchedules: model.activeSchedules,
                blockedRuleCount: model.activeBlocks.distinctRuleCount,
                lists: model.lists,
                alwaysOnRules: model.alwaysOnRules,
                isAdultPresetEnabled: model.isAdultPresetEnabled
            )
        } else {
            VStack(alignment: .leading, spacing: 32) {
                AlwaysBlockedColumn(
                    alwaysOnRuleCount: model.alwaysOnRules.count,
                    isAdultPresetEnabled: model.isAdultPresetEnabled
                )
                ForEach(model.activeSchedules) { schedule in
                    ActiveScheduleSection(definition: schedule.definition, lists: model.lists)
                }
                // Only here, in the idle column: while a session runs the column is about
                // what the session blocks.
                TodaysLimitsSection()
            }
        }
    }
}
