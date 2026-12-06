import BastionCore
import Foundation

extension BlockingState {
    @discardableResult
    public mutating func startSession(
        listIDs: Set<UUID>,
        rules: [DomainRule],
        duration: TimeInterval,
        strictness: SessionStrictness,
        at reading: ClockReading
    ) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            guard state.session == nil else {
                throw .sessionAlreadyRunning
            }
            try PolicyLimits.validate(duration, in: PolicyLimits.sessionDuration)
            guard !NamedSelection.choosesNothing(listIDs: listIDs, rules: rules) else {
                throw .noListsSelected
            }
            guard rules.count <= PolicyLimits.maximumRulesPerChange else {
                throw .limitReached
            }
            let session = FocusSession(
                strictness: strictness,
                lists: try state.configuration.lists(withIDs: listIDs),
                rules: DomainRule.distinct(rules),
                duration: duration,
                startingAt: state.clock.now
            )
            state.session = session
            return [.sessionStarted(sessionID: session.id)]
        }
    }

    /// Starts the wait before a Normal session ends early. Asking again while a request is
    /// already waiting changes nothing, so the wait cannot be restarted or shortened.
    @discardableResult
    public mutating func requestSessionEnd(at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            guard var running = state.session else {
                throw .noSessionRunning
            }
            guard running.strictness == .normal else {
                throw .sessionIsLocked
            }
            guard !running.isEndingEarly else {
                return []
            }
            let earlyEnd = state.clock.now.adding(state.configuration.cooldowns.endEarlyWait)
            guard earlyEnd < running.plannedEnd else {
                // The session is over sooner than the wait would be: nothing to gain.
                throw .nothingToChange
            }
            running.earlyEnd = earlyEnd
            state.session = running
            return [.sessionEarlyEndRequested(sessionID: running.id)]
        }
    }

    /// "Keep session": drops the early-end request; the planned end stands.
    @discardableResult
    public mutating func cancelSessionEndRequest(at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            guard var running = state.session else {
                throw .noSessionRunning
            }
            guard running.isEndingEarly else {
                throw .nothingToChange
            }
            running.earlyEnd = nil
            state.session = running
            return [.sessionEarlyEndCancelled(sessionID: running.id)]
        }
    }
}
