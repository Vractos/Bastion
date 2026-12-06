import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct SessionTests {
    private var scenario = Scenario()

    @Test mutating func blocksItsListsUntilTheTimerRunsOut() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let started = try scenario.startSession([social], for: 50 * minute, .locked)
        let sessionID = try #require(scenario.state.session?.id)

        #expect(started == [.sessionStarted(sessionID: sessionID)])
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        #expect(scenario.pass(49 * minute) == [])
        #expect(scenario.pass(1 * minute) == [.sessionEnded(sessionID: sessionID)])
        #expect(scenario.blockedNames == [])
        #expect(scenario.state.session == nil)
    }

    @Test mutating func aLockedSessionCannotBeEndedEarly() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .locked)
        #expect(throws: PolicyError.sessionIsLocked) { try scenario.requestSessionEnd() }
        #expect(scenario.sessionTimeLeft == 50 * minute)
    }

    @Test mutating func aNormalSessionEndsEarlyOnlyAfterTheWait() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        let sessionID = try #require(scenario.state.session?.id)
        scenario.pass(5 * minute)

        #expect(try scenario.requestSessionEnd() == [.sessionEarlyEndRequested(sessionID: sessionID)])
        #expect(scenario.snapshot.session?.isEndingEarly == true)
        #expect(scenario.sessionTimeLeft == 10 * minute)
        #expect(scenario.pass(9 * minute) == [])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        #expect(scenario.pass(1 * minute) == [.sessionEnded(sessionID: sessionID)])
    }

    @Test mutating func askingAgainDoesNotRestartOrShortenTheWait() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        try scenario.requestSessionEnd()
        scenario.pass(4 * minute)

        #expect(try scenario.requestSessionEnd() == [])
        #expect(scenario.sessionTimeLeft == 6 * minute)
    }

    @Test mutating func keepSessionRestoresThePlannedEnd() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        let sessionID = try #require(scenario.state.session?.id)
        try scenario.requestSessionEnd()
        scenario.pass(3 * minute)

        #expect(try scenario.cancelSessionEndRequest() == [.sessionEarlyEndCancelled(sessionID: sessionID)])
        #expect(scenario.snapshot.session?.isEndingEarly == false)
        #expect(scenario.sessionTimeLeft == 47 * minute)
    }

    @Test mutating func anEarlyEndThatWouldNotBeEarlierIsRefused() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 8 * minute, .normal)
        #expect(throws: PolicyError.nothingToChange) { try scenario.requestSessionEnd() }
    }

    @Test mutating func showsTheEndOnTheWallClock() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        let start = scenario.clock.wallTime
        try scenario.startSession([social], for: 50 * minute, .normal)
        scenario.clock.pass(5 * minute)

        // No tick in between: the request itself must bring the state up to date first.
        try scenario.requestSessionEnd()
        let status = try #require(scenario.snapshot.session)
        #expect(status.endTime == start + 15 * minute)
        #expect(status.plannedEndTime == start + 50 * minute)
    }

    @Test mutating func aFinishedSessionNeverBlocksStartingTheNext() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 1 * minute, .locked)
        let first = try #require(scenario.state.session?.id)
        scenario.clock.pass(20 * minute)

        // No tick in between: starting must notice by itself that the first session is over.
        #expect(scenario.blockedNames == [])
        let events = try scenario.startSession([social], for: 25 * minute, .normal)
        let second = try #require(scenario.state.session?.id)
        #expect(events == [.sessionEnded(sessionID: first), .sessionStarted(sessionID: second)])
    }

    @Test mutating func onlyOneSessionRunsAtATime() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        #expect(throws: PolicyError.sessionAlreadyRunning) {
            try scenario.startSession([social], for: 25 * minute, .locked)
        }
    }

    @Test(arguments: [0, 30, -5 * minute, 25 * hour, 1e300, .infinity, .nan] as [Double])
    mutating func refusesDurationsOutsideTheLimits(duration: Double) throws {
        let social = try scenario.addList("Social", sites: "x.com")
        #expect(throws: PolicyError.invalidDuration) {
            try scenario.startSession([social], for: duration, .locked)
        }
    }

    @Test mutating func refusesASessionWithoutLists() throws {
        #expect(throws: PolicyError.noListsSelected) {
            try scenario.startSession([], for: 25 * minute, .normal)
        }
        let unknown = UUID()
        #expect(throws: PolicyError.unknownList(listID: unknown)) {
            try scenario.startSession([unknown], for: 25 * minute, .normal)
        }
    }

    // MARK: - Sites of its own

    @Test mutating func aSessionOnSitesAloneBlocksThem() throws {
        try scenario.startSession([], rules: [try Fixture.rule("reddit.com")], for: 25 * minute, .locked)
        let sessionID = try #require(scenario.state.session?.id)

        let decider = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(decider.reason(for: try Fixture.domain("old.reddit.com")) == .sessionSite(sessionID: sessionID))
        #expect(scenario.blockedNames.contains("reddit.com"))
        #expect(scenario.blockedNames.contains("www.reddit.com"))

        scenario.pass(25 * minute)
        #expect(scenario.blockedNames == [])
    }

    @Test mutating func aSessionWithNothingChosenIsRefused() throws {
        #expect(throws: PolicyError.noListsSelected) {
            try scenario.startSession([], rules: [], for: 25 * minute, .normal)
        }
        #expect(scenario.state.session == nil)
    }

    @Test mutating func aSessionWithTooManySitesIsRefused() throws {
        let rules = try (0...PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("s\($0).example.org") }
        #expect(rules.count == 101)
        #expect(throws: PolicyError.limitReached) {
            try scenario.startSession([], rules: rules, for: 25 * minute, .normal)
        }
        #expect(scenario.state.session == nil)
    }

    @Test mutating func aSiteGivenTwiceIsKeptOnce() throws {
        let reddit = try Fixture.rule("reddit.com")
        let x = try Fixture.rule("x.com", .domainOnly)
        try scenario.startSession([], rules: [reddit, x, reddit, x], for: 25 * minute, .normal)
        #expect(scenario.state.session?.rules == [reddit, x])
    }

    @Test mutating func aRefusedRequestLeavesTheStateUntouched() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .locked)
        let before = scenario.state
        scenario.clock.pass(10 * minute)

        #expect(throws: PolicyError.sessionIsLocked) { try scenario.requestSessionEnd() }
        #expect(scenario.state == before)
    }

    @Test mutating func changingTheSystemTimeDoesNotShortenASession() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 2 * hour, .locked)
        scenario.clock.setWallClock(forwardBy: 12 * hour)
        #expect(scenario.state.advance(to: scenario.clock.reading) == [])
        #expect(scenario.sessionTimeLeft == 2 * hour)
    }
}
