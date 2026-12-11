import BastionCore
import Foundation

/// Read-only views of the state. Each one is computed for a given moment, so the answer never
/// includes a session or a queued change whose time has already passed.
extension BlockingState {
    public func activeBlocks(at reading: ClockReading) -> ActiveBlocks {
        advanced(to: reading).currentActiveBlocks
    }

    public func snapshot(at reading: ClockReading) -> StatusSnapshot {
        advanced(to: reading).currentSnapshot
    }

    private func advanced(to reading: ClockReading) -> BlockingState {
        var copy = self
        copy.advance(to: reading)
        return copy
    }

    var currentActiveBlocks: ActiveBlocks {
        activeBlocks(sessionLists: session.map(effectiveLists(of:)) ?? [])
    }

    private func activeBlocks(sessionLists: [BlockList]) -> ActiveBlocks {
        var sources: [ActiveBlocks.Source] = []
        if !configuration.alwaysOnRules.isEmpty {
            sources.append(.init(reason: .alwaysOn, rules: configuration.alwaysOnRules))
        }
        if let session {
            for list in sessionLists where !list.rules.isEmpty {
                sources.append(.init(reason: .session(sessionID: session.id, listID: list.id), rules: list.rules))
            }
            if !session.rules.isEmpty {
                sources.append(.init(reason: .sessionSite(sessionID: session.id), rules: session.rules))
            }
        }
        for schedule in configuration.schedules
        where activeScheduleIDs.contains(schedule.id) && !isLiftedByPass(scheduleID: schedule.id) {
            // The lists as they are now, not as they were when the window opened: a
            // schedule is standing configuration, like the always-on list. What protects
            // it is that removing a site, and shortening the schedule, wait the cooldown.
            for list in schedule.definition.lists(in: configuration.lists) where !list.rules.isEmpty {
                sources.append(.init(reason: .schedule(scheduleID: schedule.id, listID: list.id), rules: list.rules))
            }
            // A schedule's own sites are standing configuration like its lists: removing one
            // waits the cooldown.
            if !schedule.definition.rules.isEmpty {
                sources.append(.init(reason: .scheduleSite(scheduleID: schedule.id), rules: schedule.definition.rules))
            }
        }
        for limit in configuration.limits {
            guard let reason = reasonToBlock(limit) else {
                continue
            }
            let rules = limit.definition.subject.rules(in: configuration.lists)
            guard !rules.isEmpty else {
                continue
            }
            sources.append(.init(reason: reason, rules: rules))
        }
        return ActiveBlocks(sources: sources, includesAdultPreset: configuration.isAdultPresetEnabled)
    }

    /// Why the sites of a limit are blocked right now, or `nil` while they are open. An opens
    /// limit does not depend on whether usage is measured (`BlockReason.ofOpensLimit`). A
    /// limit an emergency pass lifted blocks nothing for the rest of the day.
    private func reasonToBlock(_ limit: DailyLimit) -> BlockReason? {
        if isLiftedByPass(limit) {
            return nil
        }
        return switch limit.definition.allowance {
        case .timePerDay:
            BlockReason.ofLimit(limit.id, isUsedUp: isUsedUp(limit), isUsageMeasured: isUsageMeasured)
        case .opens:
            BlockReason.ofOpensLimit(limit.id, isOpenRunning: isOpenRunning(limit))
        }
    }

    private var currentSnapshot: StatusSnapshot {
        // Worked out once: both the session's status and the active blocks need them.
        let sessionLists = session.map(effectiveLists(of:)) ?? []
        return StatusSnapshot(
            lists: configuration.lists,
            alwaysOnRules: configuration.alwaysOnRules,
            isAdultPresetEnabled: configuration.isAdultPresetEnabled,
            cooldowns: configuration.cooldowns,
            session: session.map { status(of: $0, lists: sessionLists) },
            pendingChanges: pendingChanges.map(status(of:)),
            schedules: configuration.schedules,
            // A schedule a pass lifted is not open for anyone who reads the snapshot.
            activeScheduleIDs: activeScheduleIDs.filter { !isLiftedByPass(scheduleID: $0) },
            limits: configuration.limits.map(status(of:)),
            isUsageMeasured: isUsageMeasured,
            activeBlocks: activeBlocks(sessionLists: sessionLists),
            emergencyPasses: emergencyPassStatus
        )
    }

    /// What a session blocks: each list as it was at the start, plus anything added to that
    /// list since. Sites removed from a list (or a list deleted) mid-session stay blocked.
    private func effectiveLists(of session: FocusSession) -> [BlockList] {
        session.lists.map { startedWith in
            let currentRules = configuration.existingList(startedWith.id)?.rules ?? []
            // Gotcha: a set, not `contains` on the array. This runs for every status
            // request, once a second, and a 2,000-site list made it four million comparisons.
            let startedRules = Set(startedWith.rules)
            let addedSince = currentRules.filter { !startedRules.contains($0) }
            return BlockList(id: startedWith.id, name: startedWith.name, rules: startedWith.rules + addedSince)
        }
    }

    private func status(of session: FocusSession, lists: [BlockList]) -> SessionStatus {
        SessionStatus(
            id: session.id,
            strictness: session.strictness,
            lists: lists,
            rules: session.rules,
            plannedDuration: session.plannedDuration,
            endTime: clock.wallTime(of: session.end),
            isEndingEarly: session.isEndingEarly,
            plannedEndTime: clock.wallTime(of: session.plannedEnd)
        )
    }

    func status(of limit: DailyLimit) -> LimitStatus {
        let opens = limit.definition.allowance.isOpens
            ? OpensStatus(
                used: opensUsed(of: limit),
                openEndTime: runningOpenEnd(of: limit).map(clock.wallTime(of:)),
                nextOpenTime: gapEnd(of: limit).map(clock.wallTime(of:))
            )
            : nil
        return LimitStatus(
            limit: limit, usedSeconds: usedSeconds(of: limit), isUsedUp: isUsedUp(limit), opens: opens,
            liftedByPass: isLiftedByPass(limit)
        )
    }

    private func status(of pending: PendingChange) -> PendingChangeStatus {
        PendingChangeStatus(
            id: pending.id,
            change: pending.change,
            takesEffectAt: clock.wallTime(of: pending.appliesAt),
            requestedAt: pending.requestedAt.map(clock.wallTime(of:))
        )
    }
}
