import Foundation

/// Everything the app can ask of the daemon. There is deliberately no request that sets
/// state directly: the app describes what it wants and the daemon decides what is allowed.
public enum DaemonRequest: Sendable, Codable, Equatable {
    /// Just the current snapshot; changes nothing.
    case status
    case submit(change: Change)
    case cancelPendingChange(id: UUID)
    case startSession(listIDs: Set<UUID>, duration: TimeInterval, strictness: SessionStrictness)
    /// A focus session on lists and on sites of its own (at most `PolicyLimits.maximumRulesPerChange`).
    /// A new case because a case never gets a new field: `.startSession` stays, for lists alone,
    /// so an older app's request still decodes.
    case startSessionWithSites(
        listIDs: Set<UUID>, rules: [DomainRule], duration: TimeInterval, strictness: SessionStrictness
    )
    case requestSessionEnd
    case cancelSessionEndRequest
    /// What the app sends once a second in place of `.status`: which daily limits are in
    /// use right now, and whether the app can see usage at all (`UsageMeasurement`).
    /// Answered like `.status`. Built from a `UsageReport` (`UsageReport.request`).
    ///
    /// Gotcha: no amount of time in here on purpose. The daemon credits the time that
    /// passed on its own clock, so a repeated or delayed report cannot add or hide usage.
    ///
    /// Gotcha: app and daemon are installed together, so an older app's report (with
    /// `isMeasuring` and no `measurement`) is refused as malformed, which to the daemon is
    /// silence. An unknown `measurement` reads as `.unmeasurable`.
    case reportUsage(limitIDs: Set<UUID>, measurement: UsageMeasurement)
    /// Install the release of `version`: the one the app offered and the person chose.
    /// Answered like `.status` at once; the update runs on in the daemon, and every later
    /// status shows how far it got (`StatusSnapshot.update`).
    ///
    /// Gotcha: the app names only the version, never an address. The daemon fetches the
    /// latest release itself from the pinned repository (`UpdateSource`) and goes on only if
    /// it is exactly this version and newer than its own. A request while an update runs
    /// changes nothing.
    ///
    /// Not a `Change`: it alters nothing in the blocking state. An update replaces the app
    /// and the daemon and keeps the state file and the hosts file as they are, so it can
    /// never block less.
    case installUpdate(version: AppVersion)
    /// Start an open of the opens limit `limitID`: its sites are unblocked for its minutes
    /// each, on the daemon's trusted clock. Answered like `.status`.
    ///
    /// Not a `Change`: it changes no configuration and only spends what the limit itself
    /// allows, so it can never unblock more than that limit's own block.
    ///
    /// Gotcha: the daemon checks the count, the gap, a running open and other blocks itself
    /// (`OpenAvailability`). The app's one-time token (the shield's link) is only the app's own
    /// fence against other pages; the daemon never relies on it.
    case startOpen(limitID: UUID)
    /// Use an emergency pass on `target`: end the session, or lift the limit for the rest of
    /// the day, or the schedule until its window closes. Answered like `.status`.
    ///
    /// Not a `Change`: it changes no configuration and spends only the passes the person set
    /// up, and raising that number waited the cooldown (`Change.setEmergencyPasses`).
    ///
    /// Gotcha: the daemon checks everything itself (`EmergencyPassAvailability`). The app's
    /// wait before its Use button is friction only; the daemon never relies on it.
    case useEmergencyPass(target: EmergencyPassTarget)
}
