import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// How the daemon counts the time spent on limited sites, and what it does when it cannot.
@Suite struct UsageTests {
    private static let youtubeNames = ["www.youtube.com", "youtube.com"]

    private var scenario = Scenario()

    /// A limit on youtube.com with the app measuring and nothing used yet. Starts on a
    /// Monday noon, far from midnight.
    private mutating func youtubeLimit(minutes: Int = 2) throws -> UUID {
        scenario.pass(until: .monday, 12)
        let limit = try scenario.addLimit("YouTube", site: "youtube.com", minutes: minutes)
        scenario.reportUsage()
        return limit
    }

    // MARK: - Counting

    @Test mutating func usageAccruesOnlyForTheLimitsReported() throws {
        let youtube = try youtubeLimit()
        let x = try scenario.addLimit("X", site: "x.com", minutes: 2)

        #expect(scenario.use([youtube], for: 30) == [], "usage that only accrues is not an event")
        #expect(scenario.usedSeconds(of: youtube) == 30)
        #expect(scenario.usedSeconds(of: x) == 0)

        scenario.use(for: 30)
        scenario.use([youtube, x], for: 5)
        #expect(scenario.usedSeconds(of: youtube) == 35)
        #expect(scenario.usedSeconds(of: x) == 5)
    }

    @Test mutating func nothingAccruesWhileTheAppIsNotMeasuring() throws {
        let youtube = try youtubeLimit()
        for _ in 0..<8 {
            scenario.clock.pass(1)
            scenario.reportUsage(of: [youtube], measurement: .interrupted)
        }
        #expect(scenario.usedSeconds(of: youtube) == 0)
    }

    @Test mutating func theFirstMeasuredReportOnlyStartsTheCount() throws {
        scenario.pass(until: .monday, 12)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 2)
        scenario.tickInSilence(for: 30)
        #expect(scenario.reportUsage(of: [youtube]) == [.usageMeasurementRestored])
        #expect(scenario.usedSeconds(of: youtube) == 0, "there is no earlier report to measure from")
    }

    @Test mutating func aLateReportIsChargedNoMoreThanTheCap() throws {
        let youtube = try youtubeLimit()
        scenario.tickInSilence(for: 4)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 4)

        // The app hung for eight seconds while the daemon kept ticking: within the
        // allowance, so all of it is charged.
        scenario.tickInSilence(for: 8)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 12)

        // Fourteen seconds: the site was blocked after ten, and ten is what is charged.
        scenario.tickInSilence(for: 14)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 12 + PolicyLimits.longestCreditedUsageGap)
    }

    @Test mutating func aRepeatedReportAddsNothing() throws {
        let youtube = try youtubeLimit()
        scenario.use([youtube], for: 10)
        for _ in 0..<50 {
            #expect(scenario.reportUsage(of: [youtube]) == [])
        }
        #expect(scenario.usedSeconds(of: youtube) == 10)
    }

    @Test mutating func reportsThatArriveFasterThanOnceASecondAddUpToTheTimeThatPassed() throws {
        let youtube = try youtubeLimit()
        for _ in 0..<40 {
            scenario.clock.pass(0.25)
            scenario.reportUsage(of: [youtube])
        }
        #expect(scenario.usedSeconds(of: youtube) == 10)
    }

    @Test mutating func aReportThatCannotMeasureDoesNotHideTheTimeAroundIt() throws {
        let youtube = try youtubeLimit()
        scenario.use([youtube], for: 10)
        // Three seconds in which the app says it cannot see the browser, then it can again.
        for _ in 0..<3 {
            scenario.clock.pass(1)
            scenario.reportUsage(of: [], measurement: .interrupted)
        }
        scenario.clock.pass(1)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 14, "the gap is charged, up to the cap")
    }

    @Test mutating func unknownLimitsAreIgnored() throws {
        let youtube = try youtubeLimit()
        #expect(scenario.use([UUID(), youtube], for: 5) == [])
        #expect(scenario.state.usage.entries.map(\.limitID) == [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 5)
    }

    @Test mutating func usageIsKeptOnTheTrustedClockNotTheWallClock() throws {
        let youtube = try youtubeLimit()
        scenario.use([youtube], for: 10)
        // The same day, one hour later on the wall clock only.
        scenario.clock.setWallClock(forwardBy: 1 * hour)
        scenario.use([youtube], for: 1)
        #expect(scenario.usedSeconds(of: youtube) == 11)
    }

    // MARK: - Reaching the budget

    @Test mutating func reachingTheBudgetBlocksTheSite() throws {
        let youtube = try youtubeLimit(minutes: 1)
        #expect(scenario.use([youtube], for: 59) == [])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.activeBlocks.sources.isEmpty)

        #expect(scenario.use([youtube], for: 1) == [.limitReached(limitID: youtube)])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.activeBlocks.sources == [
            .init(reason: .dailyLimit(limitID: youtube), rules: [try Fixture.rule("youtube.com")]),
        ])
        #expect(scenario.snapshot.limits.first?.isUsedUp == true)
    }

    @Test mutating func aReachedLimitIsReportedOnceAndNeverGoesOverItsBudget() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 58)
        // A late report: five seconds are charged, two are left.
        scenario.tickInSilence(for: 5)
        #expect(scenario.reportUsage(of: [youtube]) == [.limitReached(limitID: youtube)])
        #expect(scenario.usedSeconds(of: youtube) == 60)

        #expect(scenario.use([youtube], for: 30) == [])
        #expect(scenario.usedSeconds(of: youtube) == 60)
    }

    @Test mutating func theShieldCanSayWhichLimitBlocksASite() throws {
        let youtube = try youtubeLimit(minutes: 1)
        let x = try scenario.addLimit("X", site: "x.com", minutes: 1)
        scenario.use([youtube], for: 60)

        let decider = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(decider.reason(for: try Fixture.domain("m.youtube.com")) == .dailyLimit(limitID: youtube))
        #expect(decider.reason(for: try Fixture.domain("x.com")) == nil)

        scenario.tickInSilence(for: 11)
        let unmeasured = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(unmeasured.reason(for: try Fixture.domain("x.com")) == .usageUnmeasured(limitID: x))
        #expect(
            unmeasured.reason(for: try Fixture.domain("youtube.com")) == .dailyLimit(limitID: youtube),
            "a spent budget is still named as such: the site does not open when measuring is back"
        )
    }

    @Test mutating func limitsBlockInTheUsersOrderNotTheOrderTheyWereUsedIn() throws {
        let youtube = try youtubeLimit(minutes: 1)
        let x = try scenario.addLimit("X", site: "x.com", minutes: 1)
        let reddit = try scenario.addLimit("Reddit", site: "reddit.com", minutes: 1)
        for limit in [reddit, x, youtube] {
            scenario.use([limit], for: 60)
        }
        #expect(scenario.activeBlocks.sources.map(\.reason) == [
            .dailyLimit(limitID: youtube), .dailyLimit(limitID: x), .dailyLimit(limitID: reddit),
        ])

        scenario.tickInSilence(for: 11)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [
            .dailyLimit(limitID: youtube), .dailyLimit(limitID: x), .dailyLimit(limitID: reddit),
        ])
    }

    // MARK: - Midnight

    @Test mutating func usageIsClearedAtLocalMidnight() throws {
        scenario.clock.utcOffset = -3 * Int(hour)
        scenario.pass(until: .monday, 23, 58)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 1)
        scenario.reportUsage()
        scenario.use([youtube], for: 60)
        #expect(scenario.blockedNames == Self.youtubeNames)

        #expect(scenario.use(for: 59) == [], "23:59:59 is still today")
        #expect(scenario.blockedNames == Self.youtubeNames)

        #expect(scenario.use(for: 1) == [.dailyUsageReset])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.usedSeconds(of: youtube) == 0)
        #expect(scenario.snapshot.limits.first?.isUsedUp == false)

        // And the new day counts from zero.
        scenario.use([youtube], for: 20)
        #expect(scenario.usedSeconds(of: youtube) == 20)
    }

    @Test mutating func midnightIsTheLocalOneNotUTC() throws {
        scenario.clock.utcOffset = -3 * Int(hour)
        scenario.pass(until: .monday, 20, 58)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        scenario.reportUsage()
        scenario.use([youtube], for: 30)

        // 21:00 here is midnight in UTC.
        #expect(scenario.use(for: 180) == [])
        #expect(scenario.usedSeconds(of: youtube) == 30)

        #expect(scenario.passUntilMidnight() == [.dailyUsageReset])
        #expect(scenario.usedSeconds(of: youtube) == 0)
    }

    @Test mutating func aMidnightWithNothingUsedIsNotAnEvent() throws {
        _ = try youtubeLimit()
        let day = scenario.state.usage.day
        #expect(scenario.passUntilMidnight() == [])
        #expect(scenario.state.usage.day == day + 1)
    }

    @Test mutating func midnightPassedWhileTheMacWasAsleepClearsUsageOnWaking() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        #expect(scenario.pass(3 * 24 * hour) == [.dailyUsageReset])
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func settingTheDateBackDoesNotClearUsage() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        let day = scenario.state.usage.day

        // 12:01 on Monday becomes 23:01 on Sunday.
        scenario.clock.setWallClock(forwardBy: -13 * hour)
        #expect(scenario.use(for: 1) == [])
        #expect(scenario.state.usage.day == day, "the stored day never goes back")
        #expect(scenario.blockedNames == Self.youtubeNames)

        // Not even at what the wrong date takes for midnight: that is the start of the day
        // that was already counted.
        scenario.clock.pass(58 * minute)
        #expect(scenario.use(for: 120) == [])
        #expect(scenario.blockedNames == Self.youtubeNames)

        // Back on the right date it is still the same day.
        scenario.clock.setWallClock(forwardBy: 13 * hour)
        #expect(scenario.use(for: 1) == [])
        #expect(scenario.usedSeconds(of: youtube) == 60)
        #expect(scenario.state.usage.day == day)
    }

    @Test mutating func aDateSetFarBackClearsUsageByRealDaysNotByItsOwnMidnights() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        let day = scenario.state.usage.day

        // 12:01 on Monday becomes 19:01 on the Friday before.
        scenario.clock.setWallClock(forwardBy: -65 * hour)
        #expect(scenario.passUntilMidnight() == [], "a midnight, but on a day before the one counted")
        #expect(scenario.blockedNames == Self.youtubeNames)

        // The day that is counted started 24 hours ago at what is really Tuesday's midnight.
        #expect(scenario.pass(7 * hour - 1) == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.pass(1) == [.dailyUsageReset])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.state.usage.day == day, "the stored day never goes back")

        // And so on, one budget for every 24 hours that really pass.
        scenario.reportUsage()
        scenario.use([youtube], for: 60)
        #expect(scenario.pass(24 * hour - 61) == [])
        #expect(scenario.pass(1) == [.dailyUsageReset])
    }

    @Test mutating func aTimeZoneToTheWestDoesNotClearUsageEither() throws {
        scenario.pass(until: .monday, 0, 30)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 1)
        scenario.reportUsage()
        scenario.use([youtube], for: 60)

        scenario.clock.utcOffset -= Int(hour)
        #expect(scenario.use(for: 1) == [], "it is Sunday 23:31 there")
        // Midnight comes a second time; it is the day that was already counted.
        #expect(scenario.passUntilMidnight() == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.passUntilMidnight() == [.dailyUsageReset])
    }

    // MARK: - The date set forward (docs/ARCHITECTURE.md, "Known limits")

    @Test mutating func settingTheDateForwardDoesNotClearUsage() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)

        // Each step is a later day than the one before, and none of them is a new day.
        for _ in 0..<5 {
            scenario.clock.setWallClock(forwardBy: 24 * hour)
            #expect(scenario.use(for: 60) == [])
            #expect(scenario.blockedNames == Self.youtubeNames)
        }
        scenario.clock.utcOffset = 14 * Int(hour)
        #expect(scenario.use(for: 60) == [], "nor is a time zone where it is tomorrow already")
        #expect(scenario.usedSeconds(of: youtube) == 60)
    }

    @Test mutating func aDateSetForwardBringsTheNewDayAFewHoursEarlyAndNeverTwice() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        let startOfDay = scenario.state.usageDayStartedAt

        // 12:01 on Monday becomes 12:01 on Tuesday. The shortest day ends at eight in the
        // evening of the real Monday.
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        #expect(scenario.pass(8 * hour - 61) == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.pass(1) == [.dailyUsageReset])
        #expect(scenario.state.usageDayStartedAt.seconds == startOfDay.seconds + PolicyLimits.shortestUsageDay)

        // Another step forward right away: the next day is as far off as the first was.
        scenario.reportUsage()
        scenario.use([youtube], for: 60)
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        #expect(scenario.pass(PolicyLimits.shortestUsageDay - 61) == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.pass(1) == [.dailyUsageReset])
    }

    @Test mutating func aDateSetToJustBeforeMidnightDoesNotGetTwoNewDaysInARow() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)

        // Eight in the evening of Monday is set to a minute before Tuesday's midnight. The
        // day that starts must not be taken to have started almost a day ago.
        scenario.pass(8 * hour - 61)
        scenario.clock.setWallClock(forwardBy: 28 * hour - 61)
        #expect(scenario.pass(1) == [.dailyUsageReset])
        scenario.reportUsage()
        #expect(scenario.use([youtube], for: 60) == [.limitReached(limitID: youtube)])

        #expect(scenario.pass(1) == [], "midnight on the wrong clock, a minute into the new day")
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    @Test mutating func aDayTakenEarlyIsNotGivenASecondTimeAtTheRealMidnight() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        #expect(scenario.pass(8 * hour - 60) == [.dailyUsageReset])
        scenario.reportUsage()
        scenario.use([youtube], for: 60)

        // Back on the right date it is 20:02 on Monday, and Tuesday was spent in advance.
        scenario.clock.setWallClock(forwardBy: -24 * hour)
        #expect(scenario.passUntilMidnight() == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.passUntilMidnight() == [.dailyUsageReset])
    }

    @Test mutating func aDateSetFarForwardAndBackDoesNotLeaveLimitsWithoutAReset() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)

        // A month ahead for long enough to start a day there, then back to the real date.
        scenario.clock.setWallClock(forwardBy: 30 * 24 * hour)
        #expect(scenario.pass(8 * hour - 60) == [.dailyUsageReset])
        let day = scenario.state.usage.day
        scenario.clock.setWallClock(forwardBy: -30 * 24 * hour)
        scenario.reportUsage()
        scenario.use([youtube], for: 60)

        // No midnight of the coming month is a later day than the one stored. Usage is
        // cleared all the same, 24 real hours after the day before started.
        for _ in 0..<3 {
            #expect(scenario.pass(24 * hour - 61) == [])
            #expect(scenario.blockedNames == Self.youtubeNames)
            #expect(scenario.pass(1) == [.dailyUsageReset])
            #expect(scenario.blockedNames.isEmpty)
            #expect(scenario.state.usage.day == day, "the stored day never goes back")
            scenario.reportUsage()
            scenario.use([youtube], for: 60)
        }
    }

    @Test mutating func aMacThatSleepsThroughMidnightStillGetsTheNextMidnight() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)

        // Asleep from Monday noon until Tuesday noon: usage is cleared on waking, 12 hours
        // into the day. The midnight after it is only 12 hours away and still counts.
        #expect(scenario.pass(24 * hour - 60) == [.dailyUsageReset])
        scenario.reportUsage()
        scenario.use([youtube], for: 60)
        #expect(scenario.passUntilMidnight() == [.dailyUsageReset])
    }

    // MARK: - When usage cannot be measured

    @Test mutating func aNewLimitIsBlockedUntilTheAppReports() throws {
        scenario.pass(until: .monday, 12)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(scenario.activeBlocks.sources == [
            .init(reason: .usageUnmeasured(limitID: youtube), rules: [try Fixture.rule("youtube.com")]),
        ])
        #expect(scenario.blockedNames == Self.youtubeNames)

        #expect(scenario.reportUsage() == [.usageMeasurementRestored])
        #expect(scenario.snapshot.isUsageMeasured)
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func silenceBlocksLimitedSitesAfterTheAllowance() throws {
        let youtube = try youtubeLimit(minutes: 30)
        #expect(scenario.tickInSilence(for: 10) == [])
        #expect(scenario.blockedNames.isEmpty)

        #expect(scenario.tickInSilence(for: 1) == [.usageMeasurementLost])
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.usageUnmeasured(limitID: youtube)])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.tickInSilence(for: 600) == [], "it is reported once")
    }

    @Test mutating func aNewMeasuredReportUnblocksThem() throws {
        let youtube = try youtubeLimit(minutes: 30)
        scenario.use([youtube], for: 20)
        scenario.tickInSilence(for: 60)
        #expect(scenario.blockedNames == Self.youtubeNames)

        #expect(
            scenario.reportUsage(of: [], measurement: .interrupted) == [], "a report that cannot measure does not count"
        )
        #expect(scenario.blockedNames == Self.youtubeNames)

        #expect(scenario.reportUsage() == [.usageMeasurementRestored])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.usedSeconds(of: youtube) == 20, "nothing was in use in the report that came back")
    }

    @Test mutating func anAppThatCannotMeasureCountsAsSilent() throws {
        _ = try youtubeLimit(minutes: 30)
        var events: [StateEvent] = []
        for _ in 0..<11 {
            scenario.clock.pass(1)
            events += scenario.reportUsage(of: [], measurement: .interrupted)
        }
        #expect(events == [.usageMeasurementLost])
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    @Test mutating func aUsedUpLimitStaysBlockedWhenMeasuringComesBack() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        scenario.tickInSilence(for: 30)
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(
            scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: youtube)],
            "named as used up throughout"
        )

        scenario.reportUsage()
        #expect(scenario.snapshot.isUsageMeasured)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: youtube)])
    }

    @Test mutating func aReportJustPastTheAllowanceIsNotAnsweredWithLostAndRestored() throws {
        let youtube = try youtubeLimit(minutes: 30)
        #expect(scenario.tickInSilence(for: 10) == [])
        scenario.clock.pass(0.5)
        #expect(scenario.reportUsage(of: [youtube]) == [], "usage was never seen as unmeasured")
        #expect(scenario.snapshot.isUsageMeasured)
    }

    @Test mutating func anyOtherRequestPastTheAllowanceStillNoticesTheSilence() throws {
        _ = try youtubeLimit(minutes: 30)
        scenario.tickInSilence(for: 10)
        scenario.clock.pass(0.5)
        #expect(try scenario.submit(.addList(name: "Later")).contains(.usageMeasurementLost))
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    @Test mutating func updatesFiveSecondsApartStillCountAsSilence() throws {
        _ = try youtubeLimit(minutes: 30)
        #expect(scenario.pass(PolicyLimits.longestGapWhileDaemonRuns) == [])
        #expect(scenario.pass(PolicyLimits.longestGapWhileDaemonRuns) == [])
        #expect(scenario.pass(1) == [.usageMeasurementLost], "the daemon was running all along")
    }

    @Test mutating func updatesMoreThanFiveSecondsApartMeanTheDaemonWasNotRunning() throws {
        _ = try youtubeLimit(minutes: 30)
        #expect(scenario.pass(PolicyLimits.longestGapWhileDaemonRuns + 0.5) == [])
        #expect(scenario.pass(PolicyLimits.longestGapWhileDaemonRuns + 0.5) == [])
        // Neither gap counted as silence: the whole allowance is still ahead.
        #expect(scenario.tickInSilence(for: 10) == [])
        #expect(scenario.tickInSilence(for: 1) == [.usageMeasurementLost])
    }

    @Test mutating func sleepIsNotSilence() throws {
        let youtube = try youtubeLimit(minutes: 30)
        scenario.use([youtube], for: 20)

        // The lid was closed for six hours: neither the daemon nor the app ran.
        #expect(scenario.pass(6 * hour) == [])
        #expect(scenario.snapshot.isUsageMeasured)
        #expect(scenario.blockedNames.isEmpty)

        // Awake again, the app still has its usual allowance, and no more.
        #expect(scenario.tickInSilence(for: 10) == [])
        #expect(scenario.tickInSilence(for: 1) == [.usageMeasurementLost])
    }

    @Test mutating func timeAsleepIsNotChargedToALimit() throws {
        let youtube = try youtubeLimit(minutes: 30)
        scenario.use([youtube], for: 20)
        scenario.clock.pass(6 * hour)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 20)
        scenario.use([youtube], for: 5)
        #expect(scenario.usedSeconds(of: youtube) == 25)
    }

    @Test mutating func sleepDoesNotMakeUnmeasuredUsageMeasured() throws {
        _ = try youtubeLimit(minutes: 30)
        scenario.tickInSilence(for: 11)
        #expect(scenario.pass(6 * hour) == [])
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    // MARK: - A browser that cannot be read, in front

    /// One report a second that a browser Bastion cannot read is in front.
    @discardableResult
    private mutating func unmeasurable(for seconds: Int) -> [StateEvent] {
        var events: [StateEvent] = []
        for _ in 0..<seconds {
            scenario.clock.pass(1)
            events += scenario.reportUsage(measurement: .unmeasurable)
        }
        return events
    }

    @Test mutating func anUnmeasurableReportBlocksLimitedSitesAtOnce() throws {
        let youtube = try youtubeLimit(minutes: 30)
        scenario.use([youtube], for: 5)
        #expect(
            unmeasurable(for: 1) == [.usageMeasurementLost],
            "in the answer to the first report, not after the allowance"
        )
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.usageUnmeasured(limitID: youtube)])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(unmeasurable(for: 30) == [], "it is reported once")
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    @Test mutating func anUnmeasurableReportChargesNothing() throws {
        let youtube = try youtubeLimit(minutes: 30)
        scenario.use([youtube], for: 10)
        unmeasurable(for: 8)
        // Even a report that names a limit: the engine ignores it while not measuring.
        scenario.clock.pass(1)
        scenario.reportUsage(of: [youtube], measurement: .unmeasurable)
        #expect(scenario.usedSeconds(of: youtube) == 10)

        // The report that measures again charges only the second since the last one.
        scenario.clock.pass(1)
        scenario.reportUsage(of: [youtube])
        #expect(scenario.usedSeconds(of: youtube) == 11, "none of the nine unmeasurable seconds")
    }

    @Test mutating func aMeasuredReportAfterAnUnmeasurableOneResumesMeasuring() throws {
        let youtube = try youtubeLimit(minutes: 30)
        unmeasurable(for: 20)
        scenario.clock.pass(1)
        #expect(scenario.reportUsage() == [.usageMeasurementRestored])
        #expect(scenario.snapshot.isUsageMeasured)
        #expect(scenario.blockedNames.isEmpty)
        scenario.use([youtube], for: 7)
        #expect(scenario.usedSeconds(of: youtube) == 7)
        // And the usual allowance applies to silence after it.
        #expect(scenario.tickInSilence(for: 10) == [])
        #expect(scenario.tickInSilence(for: 1) == [.usageMeasurementLost])
    }

    @Test mutating func silenceStillWaitsForTheAllowance() throws {
        // Only an unmeasurable report blocks at once; an interruption and silence do not.
        _ = try youtubeLimit(minutes: 30)
        var events: [StateEvent] = []
        for _ in 0..<10 {
            scenario.clock.pass(1)
            events += scenario.reportUsage(measurement: .interrupted)
        }
        #expect(events == [])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.tickInSilence(for: 1) == [.usageMeasurementLost])
    }

    @Test mutating func neitherAnInterruptionNorSilenceEndsAnUnmeasurableSpell() throws {
        // Firefox in front, then Dia not answering, then the app frozen: still blocked
        // throughout, until a report measures.
        _ = try youtubeLimit(minutes: 30)
        unmeasurable(for: 1)
        for _ in 0..<5 {
            scenario.clock.pass(1)
            #expect(scenario.reportUsage(measurement: .interrupted) == [])
        }
        #expect(scenario.tickInSilence(for: 60) == [])
        #expect(scenario.blockedNames == Self.youtubeNames)
        #expect(scenario.reportUsage() == [.usageMeasurementRestored])
    }

    @Test mutating func sleepDoesNotEndAnUnmeasurableSpell() throws {
        _ = try youtubeLimit(minutes: 30)
        unmeasurable(for: 1)
        #expect(scenario.pass(6 * hour) == [])
        #expect(!scenario.snapshot.isUsageMeasured)
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    @Test mutating func aRestartDoesNotEndAnUnmeasurableSpell() throws {
        _ = try youtubeLimit(minutes: 30)
        unmeasurable(for: 1)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))
        #expect(restored == scenario.state)
        scenario.clock.reboot(after: 10 * minute)
        #expect(restored.advance(to: scenario.clock.reading) == [])
        #expect(!restored.snapshot(at: scenario.clock.reading).isUsageMeasured)
        #expect(restored.activeBlocks(at: scenario.clock.reading).sources.count == 1)
    }

    @Test mutating func switchingAwayFromABrowserThatCannotBeReadEarnsNoFreeTime() throws {
        // The way around a 10 s allowance: Cmd-Tab from Firefox to Finder and back
        // every few seconds. Every Firefox second is blocked, and nothing is charged.
        // Gotcha: this is the engine's view, told of the switch at the instant it happens.
        // In the app the first report follows the switch by a fraction of a second (the
        // watcher reports on the activation itself), then the hosts rewrite and the DNS
        // flush; and Firefox's own DNS cache and open connections can outlast the block
        // (docs/ARCHITECTURE.md, "Known limits").
        let youtube = try youtubeLimit(minutes: 30)
        var unblockedFirefoxSeconds = 0
        for round in 0..<50 {
            for _ in 0..<(round % 3 == 0 ? 8 : 2) {
                unmeasurable(for: 1)
                if scenario.snapshot.isUsageMeasured || scenario.blockedNames.isEmpty {
                    unblockedFirefoxSeconds += 1
                }
            }
            scenario.use(for: 1)
        }
        #expect(unblockedFirefoxSeconds == 0)
        #expect(scenario.usedSeconds(of: youtube) == 0)
    }

    @Test mutating func alternatingWithAReadBrowserChargesEveryReadSecond() throws {
        // Dia on the limited site and Firefox, one second each: Dia's seconds are all
        // charged, from the Firefox report before them, and Firefox's are all blocked.
        let youtube = try youtubeLimit(minutes: 30)
        var blockedFirefoxSeconds = 0
        for _ in 0..<60 {
            scenario.use([youtube], for: 1)
            unmeasurable(for: 1)
            if scenario.blockedNames == Self.youtubeNames {
                blockedFirefoxSeconds += 1
            }
        }
        #expect(scenario.usedSeconds(of: youtube) == 60)
        #expect(blockedFirefoxSeconds == 60)
    }

    // MARK: - Restarting

    @Test mutating func aRestartKeepsUsageAndTheDay() throws {
        let youtube = try youtubeLimit(minutes: 2)
        scenario.use([youtube], for: 45)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))
        #expect(restored == scenario.state)

        scenario.clock.reboot(after: 10 * minute)
        #expect(restored.advance(to: scenario.clock.reading) == [])
        let snapshot = restored.snapshot(at: scenario.clock.reading)
        #expect(snapshot.limits.first?.usedSeconds == 45)
        #expect(restored.usage.day == scenario.state.usage.day)
        #expect(snapshot.isUsageMeasured, "the time the Mac was off is not silence")

        // The rest of the budget is used after the restart.
        var events: [StateEvent] = []
        for _ in 0..<76 {
            scenario.clock.pass(1)
            events += restored.reportUsage(limitIDs: [youtube], measurement: .measuring, at: scenario.clock.reading)
        }
        #expect(events == [.limitReached(limitID: youtube)])
        #expect(restored.snapshot(at: scenario.clock.reading).limits.first?.usedSeconds == 120)
    }

    @Test mutating func aUsedUpLimitIsStillBlockedAfterARestart() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))

        scenario.clock.reboot(after: 1 * hour)
        restored.advance(to: scenario.clock.reading)
        #expect(
            restored.activeBlocks(at: scenario.clock.reading).sources.map(\.reason) == [.dailyLimit(limitID: youtube)]
        )
    }

    @Test mutating func aRestartOnALaterDayStartsAfresh() throws {
        let youtube = try youtubeLimit(minutes: 1)
        scenario.use([youtube], for: 60)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))

        scenario.clock.reboot(after: 24 * hour)
        #expect(restored.advance(to: scenario.clock.reading) == [.dailyUsageReset])
        #expect(restored.activeBlocks(at: scenario.clock.reading).sources.isEmpty)
    }

    @Test mutating func afterARestartTheAppStillHasToReport() throws {
        _ = try youtubeLimit(minutes: 30)
        var restored = try StateFile.decode(try StateFile.encode(scenario.state))
        scenario.clock.reboot(after: 10 * minute)
        restored.advance(to: scenario.clock.reading)

        var events: [StateEvent] = []
        for _ in 0..<11 {
            scenario.clock.pass(1)
            events += restored.advance(to: scenario.clock.reading)
        }
        #expect(events == [.usageMeasurementLost])
    }

    // MARK: - Together with sessions and schedules

    @Test mutating func aLimitAndASessionOnTheSameSite() throws {
        let youtube = try youtubeLimit(minutes: 1)
        let video = try scenario.addList("Video", sites: "youtube.com")
        try scenario.startSession([video], for: 25 * minute, .locked)
        let sessionID = try #require(scenario.state.session?.id)
        let session = BlockReason.session(sessionID: sessionID, listID: video)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [session])

        scenario.use([youtube], for: 60)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [session, .dailyLimit(limitID: youtube)])
        #expect(scenario.blockedNames == Self.youtubeNames, "blocked twice, written once")
        #expect(
            BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("youtube.com")) == session
        )

        #expect(scenario.pass(25 * minute) == [.sessionEnded(sessionID: sessionID)])
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: youtube)])
        #expect(scenario.blockedNames == Self.youtubeNames, "the session ending does not open a used-up limit")
    }

    @Test mutating func aLimitAndAScheduleOnTheSameSite() throws {
        scenario.pass(until: .monday, 8, 58)
        let video = try scenario.addList("Video", sites: "youtube.com")
        let schedule = try scenario.addSchedule("Work hours", lists: [video], on: [.monday], from: 9, to: 10)
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 1)
        scenario.reportUsage()
        scenario.use([youtube], for: 60)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: youtube)])

        #expect(scenario.use(for: 60) == [.scheduleStarted(scheduleID: schedule)])
        #expect(scenario.activeBlocks.sources.map(\.reason) == [
            .schedule(scheduleID: schedule, listID: video), .dailyLimit(limitID: youtube),
        ])

        #expect(scenario.pass(until: .monday, 10) == [.scheduleEnded(scheduleID: schedule)])
        #expect(scenario.blockedNames == Self.youtubeNames, "the window closing does not open a used-up limit")
    }

    @Test mutating func anOpenLimitDoesNotOpenASiteThatASessionBlocks() throws {
        _ = try youtubeLimit(minutes: 30)
        let video = try scenario.addList("Video", sites: "youtube.com")
        try scenario.startSession([video], for: 25 * minute, .locked)
        #expect(scenario.blockedNames == Self.youtubeNames)
    }

    // MARK: - The hosts file is not rewritten for nothing

    @Test mutating func activeBlocksStayTheSameWhileUsageOnlyAccrues() throws {
        let youtube = try youtubeLimit(minutes: 30)
        let x = try scenario.addLimit("X", site: "x.com", minutes: 1)
        scenario.use([x], for: 60)
        let blocks = scenario.activeBlocks
        for _ in 0..<300 {
            scenario.clock.pass(1.013)
            #expect(scenario.reportUsage(of: [youtube, x]) == [])
            #expect(scenario.activeBlocks == blocks)
        }
    }

    // MARK: - Opens limits count no time

    @Test mutating func aReportNamingAnOpensLimitChargesItNothing() throws {
        let youtube = try youtubeLimit(minutes: 1)
        let opens = try scenario.addOpensLimit("X", site: "x.com")
        let events = scenario.use([youtube, opens], for: 120)
        #expect(events == [.limitReached(limitID: youtube)], "the daemon does not trust the app's IDs")
        #expect(scenario.usedSeconds(of: opens) == 0)
        #expect(scenario.snapshot.limits.first { $0.id == opens }?.isUsedUp == false)
    }

    @Test mutating func unmeasuredUsageNeverBlocksAnOpensLimitAsUnmeasured() throws {
        let youtube = try youtubeLimit(minutes: 30)
        let opens = try scenario.addOpensLimit("X", site: "x.com")
        let before = scenario.activeBlocks.sources.map(\.reason)
        #expect(before == [.opensLimit(limitID: opens)])

        unmeasurable(for: 1)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [
            .usageUnmeasured(limitID: youtube), .opensLimit(limitID: opens),
        ])

        scenario.clock.pass(1)
        scenario.reportUsage()
        #expect(scenario.activeBlocks.sources.map(\.reason) == before, "measuring again changes nothing for it")
    }
}
