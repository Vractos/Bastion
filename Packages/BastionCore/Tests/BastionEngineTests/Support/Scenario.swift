import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// A state together with the clock that drives it. Every call the tests make on the state
/// goes through here, so no test has to pass the clock reading by hand.
struct Scenario {
    var clock = FakeClock()
    var state: BlockingState

    init() {
        state = BlockingState(startingAt: clock.reading)
    }

    // MARK: - Requests

    @discardableResult
    mutating func submit(_ change: Change) throws(PolicyError) -> [StateEvent] {
        try state.submit(change, at: clock.reading)
    }

    @discardableResult
    mutating func cancelPendingChange(_ id: UUID) throws(PolicyError) -> [StateEvent] {
        try state.cancelPendingChange(id, at: clock.reading)
    }

    @discardableResult
    mutating func startSession(
        _ listIDs: Set<UUID>, rules: [DomainRule] = [], for duration: Double, _ strictness: SessionStrictness
    ) throws(PolicyError) -> [StateEvent] {
        try state.startSession(
            listIDs: listIDs, rules: rules, duration: duration, strictness: strictness, at: clock.reading
        )
    }

    @discardableResult
    mutating func requestSessionEnd() throws(PolicyError) -> [StateEvent] {
        try state.requestSessionEnd(at: clock.reading)
    }

    @discardableResult
    mutating func cancelSessionEndRequest() throws(PolicyError) -> [StateEvent] {
        try state.cancelSessionEndRequest(at: clock.reading)
    }

    @discardableResult
    mutating func startOpen(_ limitID: UUID) throws(PolicyError) -> [StateEvent] {
        try state.startOpen(limitID: limitID, at: clock.reading)
    }

    @discardableResult
    mutating func useEmergencyPass(on target: EmergencyPassTarget) throws(PolicyError) -> [StateEvent] {
        try state.useEmergencyPass(on: target, at: clock.reading)
    }

    /// Creates a list with the given sites and returns its ID.
    mutating func addList(_ name: String, sites: String...) throws -> UUID {
        try submit(.addList(name: name))
        let listID = try #require(state.configuration.lists.last?.id)
        for site in sites {
            try submit(.addRule(rule: try Fixture.rule(site), to: .list(listID: listID)))
        }
        return listID
    }

    /// Creates a schedule (whole hours) and returns its ID.
    mutating func addSchedule(
        _ name: String,
        lists: Set<UUID>,
        rules: [DomainRule] = [],
        on weekdays: Set<Weekday>,
        from start: Int,
        to end: Int
    ) throws -> UUID {
        let definition = Fixture.schedule(name, lists: lists, rules: rules, on: weekdays, from: start, to: end)
        try submit(.addSchedule(definition: definition))
        return try #require(state.configuration.schedules.last?.id)
    }

    /// Creates a daily limit on one site and returns its ID.
    mutating func addLimit(_ name: String, site: String, minutes: Int) throws -> UUID {
        try submit(.addLimit(definition: try Fixture.limit(name, site: site, minutes: minutes)))
        return try #require(state.configuration.limits.last?.id)
    }

    /// Creates a daily limit on a whole list and returns its ID.
    mutating func addLimit(_ name: String, list: UUID, minutes: Int) throws -> UUID {
        try submit(.addLimit(definition: Fixture.limit(name, list: list, minutes: minutes)))
        return try #require(state.configuration.limits.last?.id)
    }

    /// Creates an opens limit on one site and its subdomains and returns its ID.
    mutating func addOpensLimit(
        _ name: String, site: String, count: Int = 5, minutesEach: Int = 20, gapMinutes: Int = 30
    ) throws -> UUID {
        let definition = try Fixture.opensLimit(
            name, site: site, count: count, minutesEach: minutesEach, gapMinutes: gapMinutes
        )
        try submit(.addLimit(definition: definition))
        return try #require(state.configuration.limits.last?.id)
    }

    /// Creates a daily limit on lists plus sites of its own and returns its ID.
    mutating func addLimit(_ name: String, lists: Set<UUID>, sites: [String], minutes: Int) throws -> UUID {
        try submit(.addLimit(definition: try Fixture.limit(name, lists: lists, sites: sites, minutes: minutes)))
        return try #require(state.configuration.limits.last?.id)
    }

    // MARK: - Usage

    /// One report from the app, at the current moment.
    @discardableResult
    mutating func reportUsage(of limitIDs: Set<UUID> = [], measurement: UsageMeasurement = .measuring) -> [StateEvent] {
        state.reportUsage(limitIDs: limitIDs, measurement: measurement, at: clock.reading)
    }

    /// The app at work for `seconds`: once a second it reports that these limits are in use
    /// (none: the browser shows something else). Returns everything that happened.
    @discardableResult
    mutating func use(_ limitIDs: Set<UUID> = [], for seconds: Int) -> [StateEvent] {
        var events: [StateEvent] = []
        for _ in 0..<seconds {
            clock.pass(1)
            events += reportUsage(of: limitIDs)
        }
        return events
    }

    /// The daemon ticking once a second for `seconds` while the app says nothing.
    @discardableResult
    mutating func tickInSilence(for seconds: Int) -> [StateEvent] {
        var events: [StateEvent] = []
        for _ in 0..<seconds {
            events += pass(1)
        }
        return events
    }

    /// How long a limit has been used today, as the app is told.
    func usedSeconds(of limitID: UUID) -> Double? {
        snapshot.limits.first { $0.id == limitID }?.usedSeconds
    }

    // MARK: - Time

    /// Lets time pass until the local clock shows this day and hour, ticking once on arrival.
    @discardableResult
    mutating func pass(until weekday: Weekday, _ hour: Int, _ minuteOfHour: Int = 0) -> [StateEvent] {
        clock.pass(until: weekday, hour, minuteOfHour)
        return state.advance(to: clock.reading)
    }

    /// Lets time pass until the next local midnight, ticking once on arrival.
    @discardableResult
    mutating func passUntilMidnight() -> [StateEvent] {
        clock.passUntilMidnight()
        return state.advance(to: clock.reading)
    }

    /// Lets time pass and ticks the state, as the daemon does.
    @discardableResult
    mutating func pass(_ seconds: Double) -> [StateEvent] {
        clock.pass(seconds)
        return state.advance(to: clock.reading)
    }

    // MARK: - Reading

    var activeBlocks: ActiveBlocks {
        state.activeBlocks(at: clock.reading)
    }

    var snapshot: StatusSnapshot {
        state.snapshot(at: clock.reading)
    }

    /// The time left in the session as the app counts it: from the snapshot's end time to
    /// the wall clock now.
    var sessionTimeLeft: TimeInterval? {
        snapshot.session?.remaining(at: clock.wallTime)
    }

    /// The names that would be written to the hosts file right now.
    var blockedNames: [String] {
        HostsSection(blocking: activeBlocks.hostsFileNames).names
    }
}
