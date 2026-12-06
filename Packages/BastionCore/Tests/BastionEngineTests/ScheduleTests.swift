import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct ScheduleTests {

    private var scenario = Scenario()

    /// A "Social" list and a weekday 09:00–18:00 schedule that blocks it. Starts on a Sunday
    /// noon, outside every window.
    private mutating func workHours() throws -> (list: UUID, schedule: UUID) {
        scenario.pass(until: .sunday, 12)
        let social = try scenario.addList("Social", sites: "x.com")
        let schedule = try scenario.addSchedule("Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 18)
        return (social, schedule)
    }

    private func definition(_ id: UUID) throws -> ScheduleDefinition {
        try #require(scenario.state.configuration.schedules.first { $0.id == id }).definition
    }

    // MARK: - Windows open and close with the local clock

    @Test mutating func aScheduleBlocksOnlyInsideItsWindow() throws {
        let (_, schedule) = try workHours()
        #expect(scenario.blockedNames.isEmpty)

        #expect(scenario.pass(until: .monday, 9) == [.scheduleStarted(scheduleID: schedule)])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        #expect(scenario.snapshot.activeScheduleIDs == [schedule])

        #expect(scenario.pass(until: .monday, 18) == [.scheduleEnded(scheduleID: schedule)])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.snapshot.activeScheduleIDs.isEmpty)
    }

    @Test mutating func nothingIsReportedWhileAWindowJustStaysOpen() throws {
        _ = try workHours()
        scenario.pass(until: .monday, 9)
        #expect(scenario.pass(1) == [])
        #expect(scenario.pass(hour) == [])
    }

    @Test mutating func aScheduleAddedInsideItsWindowBlocksAtOnce() throws {
        scenario.pass(until: .wednesday, 10)
        let social = try scenario.addList("Social", sites: "x.com")
        let events = try scenario.submit(
            .addSchedule(
                definition: Fixture.schedule("Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 18)
            )
        )
        let schedule = try #require(scenario.state.configuration.schedules.first?.id)
        #expect(events.contains(.scheduleStarted(scheduleID: schedule)))
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
    }

    @Test mutating func aNightWindowRunsIntoTheNextMorning() throws {
        scenario.pass(until: .friday, 12)
        let social = try scenario.addList("Social", sites: "x.com")
        _ = try scenario.addSchedule("Wind-down", lists: [social], on: [.friday], from: 22, to: 7)
        scenario.pass(until: .friday, 22)
        #expect(!scenario.blockedNames.isEmpty)
        scenario.pass(until: .saturday, 6, 59)
        #expect(!scenario.blockedNames.isEmpty)
        scenario.pass(until: .saturday, 7)
        #expect(scenario.blockedNames.isEmpty)
        scenario.pass(until: .saturday, 22)
        #expect(scenario.blockedNames.isEmpty, "Saturday night is not one of its days")
    }

    @Test mutating func sitesAddedToTheListAreBlockedInTheOpenWindow() throws {
        let (social, _) = try workHours()
        scenario.pass(until: .monday, 10)
        try scenario.submit(.addRule(rule: try Fixture.rule("reddit.com"), to: .list(listID: social)))
        #expect(scenario.blockedNames.contains("reddit.com"))
    }

    @Test mutating func theShieldCanSayWhichScheduleBlocksASite() throws {
        let (social, schedule) = try workHours()
        scenario.pass(until: .monday, 10)
        let decider = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .schedule(scheduleID: schedule, listID: social))
    }

    // MARK: - Sites of its own

    @Test mutating func aSchedulesOwnSiteIsBlockedOnlyInsideItsWindow() throws {
        scenario.pass(until: .sunday, 12)
        let social = try scenario.addList("Social", sites: "x.com")
        let schedule = try scenario.addSchedule(
            "Work hours", lists: [social], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
            from: 9, to: 18
        )
        #expect(scenario.blockedNames.isEmpty)

        scenario.pass(until: .monday, 10)
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        let decider = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(decider.reason(for: try Fixture.domain("old.reddit.com")) == .scheduleSite(scheduleID: schedule))
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .schedule(scheduleID: schedule, listID: social))

        scenario.pass(until: .monday, 18)
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func aScheduleWithOnlySitesBlocks() throws {
        scenario.pass(until: .sunday, 12)
        let schedule = try scenario.addSchedule(
            "Work hours", lists: [], rules: [try Fixture.rule("youtube.com")], on: Weekday.workdays, from: 9, to: 18
        )
        #expect(scenario.pass(until: .monday, 9) == [.scheduleStarted(scheduleID: schedule)])
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"])
    }

    @Test mutating func addingASiteToAScheduleIsInstant() throws {
        let (social, schedule) = try workHours()
        let more = Fixture.schedule(
            "Work hours", lists: [social], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
            from: 9, to: 18
        )
        #expect(try scenario.submit(.updateSchedule(scheduleID: schedule, definition: more)) == [
            .changeApplied(change: .updateSchedule(scheduleID: schedule, definition: more)),
        ])
        #expect(try definition(schedule) == more)
    }

    @Test mutating func removingASiteFromAScheduleWaits() throws {
        scenario.pass(until: .sunday, 12)
        let social = try scenario.addList("Social", sites: "x.com")
        let schedule = try scenario.addSchedule(
            "Work hours", lists: [social], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
            from: 9, to: 18
        )
        let fewer = Fixture.schedule("Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 18)
        let events = try scenario.submit(.updateSchedule(scheduleID: schedule, definition: fewer))
        let pending = try #require(scenario.snapshot.pendingChanges.first)
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(try definition(schedule).rules == [try Fixture.rule("reddit.com")])

        scenario.pass(until: .monday, 10)
        #expect(scenario.blockedNames.contains("reddit.com"), "still blocked while the change waits")
    }

    @Test mutating func aSiteGivenTwiceIsKeptOnce() throws {
        scenario.pass(until: .sunday, 12)
        let reddit = try Fixture.rule("reddit.com")
        let x = try Fixture.rule("x.com", .domainOnly)
        let schedule = try scenario.addSchedule(
            "Work hours", lists: [], rules: [reddit, x, reddit, x], on: Weekday.workdays, from: 9, to: 18
        )
        #expect(try definition(schedule).rules == [reddit, x])
    }

    @Test mutating func aScheduleWithTooManySitesIsRefused() throws {
        let rules = try (0...PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("s\($0).example.org") }
        #expect(throws: PolicyError.limitReached) {
            _ = try scenario.addSchedule("Work hours", lists: [], rules: rules, on: Weekday.workdays, from: 9, to: 18)
        }
        #expect(scenario.snapshot.schedules.isEmpty)
    }

    @Test mutating func aSessionAndAScheduleBlockSideBySide() throws {
        let (_, schedule) = try workHours()
        let video = try scenario.addList("Video", sites: "youtube.com")
        scenario.pass(until: .monday, 17, 30)
        try scenario.startSession([video], for: hour, .locked)
        #expect(Set(scenario.blockedNames) == ["x.com", "www.x.com", "youtube.com", "www.youtube.com"])

        #expect(scenario.pass(until: .monday, 18) == [.scheduleEnded(scheduleID: schedule)])
        #expect(Set(scenario.blockedNames) == ["youtube.com", "www.youtube.com"])
    }

    // MARK: - Blocking more is instant, blocking less waits

    @Test mutating func makingAScheduleLongerIsInstant() throws {
        let (social, schedule) = try workHours()
        let longer = Fixture.schedule("Work hours", lists: [social], on: Weekday.workdays, from: 8, to: 19)
        #expect(try scenario.submit(.updateSchedule(scheduleID: schedule, definition: longer)) == [
            .changeApplied(change: .updateSchedule(scheduleID: schedule, definition: longer)),
        ])
        #expect(try definition(schedule) == longer)
    }

    @Test mutating func makingAScheduleShorterWaitsOutTheCooldown() throws {
        let (social, schedule) = try workHours()
        scenario.pass(until: .monday, 13)
        let shorter = Fixture.schedule("Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 12)
        let events = try scenario.submit(.updateSchedule(scheduleID: schedule, definition: shorter))
        #expect(events.count == 1)
        #expect(scenario.snapshot.pendingChanges.map(\.change) == [
            .updateSchedule(scheduleID: schedule, definition: shorter)
        ])

        scenario.pass(until: .monday, 17)
        #expect(!scenario.blockedNames.isEmpty, "still the old hours while the change waits")

        let later = scenario.pass(until: .tuesday, 13)
        #expect(later.contains(.scheduleEnded(scheduleID: schedule)), "the change came due inside the old window")
        #expect(scenario.blockedNames.isEmpty)
        #expect(try definition(schedule) == shorter)
    }

    @Test mutating func movingAScheduleIsALooseningAsAWhole() throws {
        let (social, schedule) = try workHours()
        let later = Fixture.schedule("Work hours", lists: [social], on: Weekday.workdays, from: 10, to: 19)
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: later))
        #expect(scenario.snapshot.pendingChanges.count == 1)
        #expect(try definition(schedule).startMinute == 9 * 60)
    }

    @Test mutating func takingADayOrAListOutIsALoosening() throws {
        let (social, schedule) = try workHours()
        let video = try scenario.addList("Video", sites: "youtube.com")
        let both = Fixture.schedule("Work hours", lists: [social, video], on: Weekday.workdays, from: 9, to: 18)
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: both))
        #expect(scenario.snapshot.pendingChanges.isEmpty, "adding a list blocks more")

        let noFridays = Fixture.schedule(
            "Work hours", lists: [social, video], on: Weekday.workdays.subtracting([.friday]), from: 9, to: 18
        )
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: noFridays))
        #expect(scenario.snapshot.pendingChanges.count == 1)

        // The newest wish about the same schedule replaces the queued one.
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: Fixture.schedule(
            "Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 18
        )))
        #expect(scenario.snapshot.pendingChanges.count == 1)
        #expect(try definition(schedule) == both)
    }

    @Test mutating func renamingAScheduleIsInstantAndNotALoosening() throws {
        let (social, schedule) = try workHours()
        let renamed = Fixture.schedule("  Office  ", lists: [social], on: Weekday.workdays, from: 9, to: 18)
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: renamed))
        #expect(try definition(schedule).name == "Office")
        #expect(scenario.snapshot.pendingChanges.isEmpty)
        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.updateSchedule(scheduleID: schedule, definition: renamed))
        }
    }

    @Test mutating func deletingAScheduleWaitsAndCanBeCancelled() throws {
        let (_, schedule) = try workHours()
        try scenario.submit(.deleteSchedule(scheduleID: schedule))
        let pending = try #require(scenario.snapshot.pendingChanges.first)
        scenario.pass(until: .monday, 10)
        #expect(!scenario.blockedNames.isEmpty)

        try scenario.cancelPendingChange(pending.id)
        scenario.pass(until: .wednesday, 10)
        #expect(!scenario.blockedNames.isEmpty, "the cancelled deletion never happened")
    }

    @Test mutating func aDeletionThatComesDueInsideTheWindowEndsIt() throws {
        let (_, schedule) = try workHours()
        scenario.pass(until: .monday, 10)
        try scenario.submit(.deleteSchedule(scheduleID: schedule))
        let events = scenario.pass(until: .tuesday, 10)
        #expect(events.contains(.scheduleEnded(scheduleID: schedule)))
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.snapshot.schedules.isEmpty)
    }

    @Test mutating func aSiteRemovalStillWaitsItsCooldownInsideAWindow() throws {
        let (social, _) = try workHours()
        scenario.pass(until: .monday, 10)
        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social)))
        scenario.pass(until: .monday, 17)
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
    }

    // MARK: - Lists going away

    @Test mutating func aDeletedListLeavesItsSchedules() throws {
        let (social, schedule) = try workHours()
        let empty = try scenario.addList("Empty")
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: Fixture.schedule(
            "Work hours", lists: [social, empty], on: Weekday.workdays, from: 9, to: 18
        )))
        try scenario.submit(.deleteList(listID: empty))
        #expect(try definition(schedule).listIDs == [social])
    }

    @Test mutating func aQueuedEditForgetsAListThatWasDeletedMeanwhile() throws {
        let (social, schedule) = try workHours()
        let empty = try scenario.addList("Empty")
        // Fewer hours, one more list: a loosening, so it waits.
        try scenario.submit(.updateSchedule(scheduleID: schedule, definition: Fixture.schedule(
            "Work hours", lists: [social, empty], on: Weekday.workdays, from: 9, to: 12
        )))
        try scenario.submit(.deleteList(listID: empty))
        scenario.pass(25 * hour)
        #expect(try definition(schedule).listIDs == [social])
        #expect(try definition(schedule).endMinute == 12 * 60)
    }

    @Test mutating func aScheduleWithoutListsCanBeDeletedAtOnce() throws {
        scenario.pass(until: .sunday, 12)
        let empty = try scenario.addList("Empty")
        let schedule = try scenario.addSchedule("Later", lists: [empty], on: Weekday.workdays, from: 9, to: 18)
        try scenario.submit(.deleteList(listID: empty))
        try scenario.submit(.deleteSchedule(scheduleID: schedule))
        #expect(scenario.snapshot.schedules.isEmpty)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    // MARK: - What is refused

    @Test mutating func anIncompleteScheduleIsRefused() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        func add(_ definition: ScheduleDefinition) throws(PolicyError) {
            try scenario.submit(.addSchedule(definition: definition))
        }
        #expect(throws: PolicyError.noListsSelected) {
            try add(Fixture.schedule("Work", lists: [], rules: [], on: Weekday.workdays, from: 9, to: 18))
        }
        #expect(throws: PolicyError.self) {
            try add(Fixture.schedule("Work", lists: [UUID()], on: Weekday.workdays, from: 9, to: 18))
        }
        #expect(throws: PolicyError.invalidSchedule) {
            try add(Fixture.schedule("Work", lists: [social], on: [], from: 9, to: 18))
        }
        #expect(throws: PolicyError.invalidSchedule) {
            try add(Fixture.schedule("Work", lists: [social], on: Weekday.workdays, from: 9, to: 9))
        }
        #expect(throws: PolicyError.invalidSchedule) {
            try add(Fixture.schedule("Work", lists: [social], on: Weekday.workdays, from: 9, to: 24))
        }
        #expect(throws: PolicyError.invalidSchedule) {
            try add(Fixture.schedule("Work", lists: [social], on: Weekday.workdays, from: -1, to: 18))
        }
        #expect(throws: PolicyError.invalidName) {
            try add(Fixture.schedule("   ", lists: [social], on: Weekday.workdays, from: 9, to: 18))
        }
        #expect(scenario.snapshot.schedules.isEmpty)
    }

    @Test mutating func anUnknownScheduleIsRefused() throws {
        let (social, _) = try workHours()
        let unknown = UUID()
        #expect(throws: PolicyError.unknownSchedule(scheduleID: unknown)) {
            try scenario.submit(.deleteSchedule(scheduleID: unknown))
        }
        #expect(throws: PolicyError.unknownSchedule(scheduleID: unknown)) {
            try scenario.submit(.updateSchedule(scheduleID: unknown, definition: Fixture.schedule(
                "Work", lists: [social], on: Weekday.workdays, from: 9, to: 18
            )))
        }
    }

    @Test mutating func thereIsALimitToTheNumberOfSchedules() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        for number in 1...PolicyLimits.maximumSchedules {
            _ = try scenario.addSchedule("Schedule \(number)", lists: [social], on: [.monday], from: 9, to: 10)
        }
        #expect(throws: PolicyError.limitReached) {
            _ = try scenario.addSchedule("One too many", lists: [social], on: [.monday], from: 9, to: 10)
        }
    }

    // MARK: - The local clock (docs/ARCHITECTURE.md, "Known limits")

    @Test mutating func schedulesFollowTheWallClockUnlikeSessions() throws {
        _ = try workHours()
        scenario.pass(until: .monday, 8)
        scenario.clock.setWallClock(forwardBy: 2 * hour)
        scenario.pass(1)
        #expect(!scenario.blockedNames.isEmpty, "the date was set to 10:00, so the window is open")
    }

    @Test mutating func aChangeOfTimeZoneMovesTheWindow() throws {
        _ = try workHours()
        scenario.pass(until: .monday, 8, 30)
        #expect(scenario.blockedNames.isEmpty)
        scenario.clock.utcOffset += Int(hour)
        scenario.pass(1)
        #expect(!scenario.blockedNames.isEmpty, "one zone to the east it is 09:30")
    }

    @Test mutating func afterARestartTheWindowIsJudgedAfresh() throws {
        let (_, schedule) = try workHours()
        scenario.pass(until: .monday, 17)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))
        #expect(restored.activeScheduleIDs == [schedule])

        scenario.clock.reboot(after: 2 * hour)
        #expect(restored.advance(to: scenario.clock.reading) == [.scheduleEnded(scheduleID: schedule)])
        #expect(restored.activeBlocks(at: scenario.clock.reading).sources.isEmpty)
    }
}
