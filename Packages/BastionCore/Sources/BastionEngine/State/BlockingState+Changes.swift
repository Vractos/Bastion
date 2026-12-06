import BastionCore
import Foundation

extension BlockingState {
    /// Handles a change request: applies it at once if it blocks more (or is neutral), queues
    /// it behind the loosening cooldown if it blocks less.
    ///
    /// Asking for a change that is already queued returns no events and leaves its cooldown
    /// untouched, so repeating a request never restarts or shortens the wait.
    @discardableResult
    public mutating func submit(_ change: Change, at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            try state.handle(change)
        }
    }

    /// Cancelling a queued change makes Bastion block more, so it is instant.
    @discardableResult
    public mutating func cancelPendingChange(_ id: UUID, at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            guard !state.removePendingChanges(where: { $0.id == id }).isEmpty else {
                throw .unknownPendingChange(id: id)
            }
            return [.changeCancelled(pendingChangeID: id)]
        }
    }

    private mutating func handle(_ change: Change) throws(PolicyError) -> [StateEvent] {
        if pendingChanges.contains(where: { $0.change == change }) {
            return []
        }
        // The newest wish wins: whatever was queued about the same thing is withdrawn. Adding
        // a site back cancels its queued removal, and a new value for a setting replaces a
        // queued one (with a fresh, full cooldown if it still blocks less).
        let withdrawn = removePendingChanges(where: { $0.change.target.overlaps(change.target) })
            .map { StateEvent.changeCancelled(pendingChangeID: $0.id) }

        switch try configuration.effect(of: change) {
        case .unchanged:
            guard !withdrawn.isEmpty else {
                throw .nothingToChange
            }
            return withdrawn
        case .blocksMore, .neutral:
            _ = configuration.apply(change)
            return withdrawn + [.changeApplied(change: change)]
        case .blocksLess:
            let pending = PendingChange(
                change: change, appliesAt: clock.now.adding(configuration.cooldowns.loosening), requestedAt: clock.now
            )
            pendingChanges.append(pending)
            return withdrawn + [.changeQueued(pendingChangeID: pending.id)]
        }
    }
}
