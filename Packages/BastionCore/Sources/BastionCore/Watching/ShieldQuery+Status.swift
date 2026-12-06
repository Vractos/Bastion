import Foundation

extension ShieldQuery {
    /// The same, with what the page says about the block looked up in the daemon's last
    /// status: the schedule behind the reason (one of its lists or a site of its own) is named
    /// and counted down to its closing time, any other block to the session's end, a used-up
    /// limit names its daily budget, and an opens limit says whether an open can start from
    /// this shield.
    ///
    /// - Parameters:
    ///   - activeBlocks: what blocks what now, so an opens shield whose host something else
    ///     also blocks shows no button (an open would unblock nothing).
    ///   - openToken: the opens limit's current one-time token (`OpenTokenBook`); `nil`
    ///     gives the shield no button.
    ///   - linkScheme: the scheme of the button's link (one of `OpenLink.schemes`).
    ///   - timeZone: the local time a schedule closes in.
    public static func items(
        host: Domain,
        reason: BlockReason,
        session: SessionStatus?,
        schedules: [Schedule],
        limits: [LimitStatus],
        activeBlocks: ActiveBlocks,
        openToken: OpenToken?,
        linkScheme: String,
        clock: ShieldClock,
        returnURL: String,
        appearance: ShieldAppearance,
        now: Date,
        timeZone: TimeZone
    ) -> [URLQueryItem] {
        let schedule = schedule(blocking: reason, in: schedules)
        return items(
            host: host,
            reason: reason,
            countdownEnd: schedule?.definition.closingTime(after: now, timeZone: timeZone) ?? session?.endTime,
            clock: clock,
            scheduleName: schedule?.definition.name,
            limitMinutes: minutes(ofLimitBehind: reason, in: limits),
            opens: opens(
                behind: reason, in: limits, host: host, activeBlocks: activeBlocks, openToken: openToken,
                linkScheme: linkScheme
            ),
            returnURL: returnURL,
            appearance: appearance,
            now: now
        )
    }

    private static func schedule(blocking reason: BlockReason, in schedules: [Schedule]) -> Schedule? {
        guard let scheduleID = reason.scheduleID else {
            return nil
        }
        return schedules.first { $0.id == scheduleID }
    }

    /// The daily budget the page names when it is used up; `nil` for every other reason,
    /// and for a limit that was deleted a moment ago.
    private static func minutes(ofLimitBehind reason: BlockReason, in limits: [LimitStatus]) -> Int? {
        guard case .dailyLimit(let limitID) = reason else {
            return nil
        }
        return limits.first { $0.id == limitID }?.limit.definition.minutesPerDay
    }

    /// What an opens shield says about its limit; `nil` for every other reason, and for a
    /// limit that was deleted a moment ago or is no longer an opens limit.
    ///
    /// Whether an open can start is `OpenAvailability`, the same rule the daemon refuses by.
    /// For a shield the one host matters, so another opens limit on it hides the button.
    private static func opens(
        behind reason: BlockReason, in limits: [LimitStatus], host: Domain, activeBlocks: ActiveBlocks,
        openToken: OpenToken?, linkScheme: String
    ) -> ShieldOpens? {
        guard let limitID = reason.opensLimitID, let status = limits.first(where: { $0.id == limitID }),
              case .opens(let count, let minutesEach, let gapMinutes) = status.limit.definition.allowance
        else {
            return nil
        }
        return ShieldOpens(
            limitID: limitID,
            availability: OpenAvailability.of(status, sites: [host], activeBlocks: activeBlocks),
            opensLeft: status.opensLeft,
            count: count,
            minutesEach: minutesEach,
            gapMinutes: gapMinutes,
            token: openToken,
            linkScheme: linkScheme
        )
    }
}
