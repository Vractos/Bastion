import Foundation

/// Whether an open of an opens limit can start now, and if not, why. The one rule: the
/// daemon's `startOpen`, the Limits row's button and the shield all ask it.
public enum OpenAvailability: Sendable, Equatable {
    case available
    case notAnOpensLimit
    /// An open runs already, until this wall time.
    case running(until: Date)
    /// Every open of today is used.
    case noneLeft
    /// The gap after the last open runs until this wall time.
    case waitingForGap(until: Date)
    /// The limit covers no site right now (its lists are empty).
    case nothingToOpen
    /// Every site that matters is blocked by something else, so an open would unblock nothing.
    case blockedElsewhere

    /// What the limit's own state allows, in this order: not an opens limit, running, none
    /// left, gap. `available` otherwise. For the wording of a row.
    ///
    /// Gotcha: the times are wall-clock display values; whether each is present was decided
    /// on the trusted clock by the daemon, which is what the daemon itself relies on. So this
    /// never compares them with a clock.
    public static func of(_ status: LimitStatus) -> OpenAvailability {
        guard case .opens = status.limit.definition.allowance else {
            return .notAnOpensLimit
        }
        // Fail closed: a daemon of before sends no opens status.
        guard let opens = status.opens else {
            return .noneLeft
        }
        if let end = opens.openEndTime {
            return .running(until: end)
        }
        if status.opensLeft == 0 {
            return .noneLeft
        }
        if let next = opens.nextOpenTime {
            return .waitingForGap(until: next)
        }
        return .available
    }

    /// The whole rule over every site of the limit, the lists taken as they are now: what the
    /// daemon's `startOpen` and the Limits row ask. The sites are only worked out once the
    /// limit's own state allows an open, which most of the day it does not.
    public static func of(_ status: LimitStatus, lists: [BlockList], activeBlocks: ActiveBlocks) -> OpenAvailability {
        let own = of(status)
        guard own == .available else {
            return own
        }
        let sites = status.limit.definition.subject.rules(in: lists).map(\.domain)
        return of(status, sites: sites, activeBlocks: activeBlocks)
    }

    /// The whole rule: the limit's own state first (`of(_:)`), then `nothingToOpen` for no
    /// sites, then `blockedElsewhere` when another source blocks every one of `sites`.
    ///
    /// - Parameter sites: the domains an open would have to unblock to be worth it: every site
    ///   of the limit (`of(_:lists:activeBlocks:)`), or the one host for a shield.
    public static func of(_ status: LimitStatus, sites: [Domain], activeBlocks: ActiveBlocks) -> OpenAvailability {
        let own = of(status)
        guard own == .available else {
            return own
        }
        if sites.isEmpty {
            return .nothingToOpen
        }
        if activeBlocks.blocksEvery(sites, besides: .opensLimit(limitID: status.id)) {
            return .blockedElsewhere
        }
        return .available
    }

    /// The wall time the state ends at: the end of the running open, or of the gap; `nil` for
    /// every other state. A view that words the state with the time left words it again
    /// while this is set.
    public var endTime: Date? {
        switch self {
        case .running(let until), .waitingForGap(let until):
            until
        case .available, .notAnOpensLimit, .noneLeft, .nothingToOpen, .blockedElsewhere:
            nil
        }
    }

    /// The refusal the daemon answers `startOpen` with, or `nil` when an open can start.
    public func refusal(limitID: UUID) -> PolicyError? {
        switch self {
        case .available:
            nil
        case .notAnOpensLimit:
            .notAnOpensLimit(limitID: limitID)
        case .running:
            .openAlreadyRunning
        case .noneLeft:
            .noOpensLeft
        case .waitingForGap:
            .waitingForGap
        case .nothingToOpen:
            .nothingToChange
        case .blockedElsewhere:
            .blockedForAnotherReason
        }
    }
}
