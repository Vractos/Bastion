import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct BlockingCoordinatorTests {
    private let harness: CoordinatorHarness

    init() throws {
        harness = try CoordinatorHarness()
    }

    private var alwaysOnX: DaemonRequest {
        get throws { .submit(change: .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList)) }
    }

    // MARK: - Starting

    @Test func aFirstRunSavesAnEmptyStateAndLeavesTheHostsFileAlone() async throws {
        let coordinator = try await harness.makeCoordinator()
        let (snapshot, health) = try await harness.exchange(.status, with: coordinator)

        #expect(snapshot.lists.isEmpty)
        #expect(health == .healthy)
        #expect(FileManager.default.fileExists(atPath: harness.stateFile.path))
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(harness.hostsFileChanges.values.isEmpty)
        #expect(harness.problems.values.isEmpty)
    }

    @Test func refusesRequestsBeforeItWasStarted() async throws {
        #expect(await harness.isUnavailable(try harness.makeIdleCoordinator()))
    }

    // MARK: - Requests

    @Test func aChangeIsSavedAndWrittenToTheHostsFile() async throws {
        let coordinator = try await harness.makeCoordinator()
        let (snapshot, health) = try await harness.exchange(try alwaysOnX, with: coordinator)

        #expect(snapshot.alwaysOnRules == [try Fixture.rule("x.com")])
        #expect(health == .healthy)
        #expect(try harness.blockedNamesInHostsFile() == ["www.x.com", "x.com"])
        #expect(harness.hostsFileChanges.values.count == 1)
        #expect(try harness.hostsText().hasPrefix(CoordinatorHarness.originalHosts))
    }

    @Test func severalSitesInOneRequestRewriteTheHostsFileOnce() async throws {
        let coordinator = try await harness.makeCoordinator()
        let sites = [try Fixture.rule("x.com"), try Fixture.rule("reddit.com"), try Fixture.rule("youtube.com")]
        try await harness.send(.submit(change: .addRules(rules: sites, to: .alwaysOnList)), to: coordinator)

        #expect(
            try harness.blockedNamesInHostsFile()
                == ["reddit.com", "www.reddit.com", "www.x.com", "www.youtube.com", "x.com", "youtube.com"]
        )
        #expect(harness.hostsFileChanges.values.count == 1)
    }

    @Test func aListMadeWithItsSitesInUseRewritesTheHostsFileOncePerRequest() async throws {
        let coordinator = try await harness.makeCoordinator()
        let sites = [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        let created = try await harness.send(
            .submit(change: .addListWithRules(name: "Social", rules: sites)), to: coordinator
        )
        let social = try #require(created.lists.first)
        #expect(social.rules == sites)
        #expect(harness.hostsFileChanges.values.isEmpty, "a list blocks nothing until it is used")

        try await harness.send(
            .startSession(listIDs: [social.id], duration: 25 * minute, strictness: .normal), to: coordinator
        )
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        #expect(harness.hostsFileChanges.values.count == 1)
    }

    @Test func aRefusedRequestChangesNothing() async throws {
        let coordinator = try await harness.makeCoordinator()
        let before = try Data(contentsOf: harness.stateFile)

        #expect(await coordinator.handle(.requestSessionEnd) == .refused(error: .noSessionRunning))
        #expect(try Data(contentsOf: harness.stateFile) == before)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func aScheduleWritesTheHostsFileWhenItsWindowOpensAndCloses() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .sunday, 12)
        let social = try await harness.addList("Social", sites: "reddit.com", to: coordinator)
        let workHours = ScheduleDefinition(
            name: "Work hours", listIDs: [social], weekdays: [.monday], startMinute: 9 * 60, endMinute: 18 * 60
        )
        let added = try await harness.send(.submit(change: .addSchedule(definition: workHours)), to: coordinator)
        #expect(added.schedules.map(\.definition) == [workHours])
        #expect(try harness.blockedNamesInHostsFile().isEmpty)

        harness.clock.pass(until: .monday, 9)
        await harness.tick(coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        harness.clock.pass(until: .monday, 18)
        await harness.tick(coordinator)
        #expect(try harness.blockedNamesInHostsFile().isEmpty)
    }

    @Test func aSessionBlocksUntilItsTimerRunsOut() async throws {
        let coordinator = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: coordinator)
        let started = try await harness.send(
            .startSession(listIDs: [social], duration: 25 * minute, strictness: .locked), to: coordinator
        )
        #expect(started.session?.remaining(at: harness.clock.wallTime) == 25 * minute)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        harness.clock.pass(24 * minute)
        await coordinator.tick()
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        harness.clock.pass(1 * minute)
        await coordinator.tick()
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(try await harness.send(.status, to: coordinator).session == nil)
    }

    @Test func anOpenRewritesTheHostsFileWhenItStartsAndWhenItEnds() async throws {
        let coordinator = try await harness.makeCoordinator()
        let added = try await harness.send(
            .submit(change: .addLimit(definition: try Fixture.opensLimit("X", site: "x.com", minutesEach: 20))),
            to: coordinator
        )
        let limitID = try #require(added.limits.first?.id)
        #expect(try harness.blockedNamesInHostsFile() == ["www.x.com", "x.com"])

        let opened = try await harness.send(.startOpen(limitID: limitID), to: coordinator)
        #expect(opened.limits.first?.opens?.isOpenRunning == true)
        #expect(try harness.blockedNamesInHostsFile().isEmpty)

        harness.clock.pass(20 * minute)
        await coordinator.tick()
        #expect(try harness.blockedNamesInHostsFile() == ["www.x.com", "x.com"])
    }

    @Test func aSessionWithSitesOfItsOwnBlocksThemToo() async throws {
        let coordinator = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: coordinator)
        let started = try await harness.send(
            .startSessionWithSites(
                listIDs: [social], rules: [try Fixture.rule("x.com")], duration: 25 * minute, strictness: .normal
            ),
            to: coordinator
        )
        #expect(started.session?.rules == [try Fixture.rule("x.com")])
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        #expect(harness.hostsFileChanges.values.count == 1)

        harness.clock.pass(25 * minute)
        await coordinator.tick()
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func aSessionOnSitesAloneRewritesTheHostsFile() async throws {
        let coordinator = try await harness.makeCoordinator()
        let started = try await harness.send(
            .startSessionWithSites(
                listIDs: [], rules: [try Fixture.rule("youtube.com")], duration: 25 * minute, strictness: .locked
            ),
            to: coordinator
        )
        #expect(started.session?.lists.isEmpty == true)
        #expect(try harness.blockedNamesInHostsFile() == ["www.youtube.com", "youtube.com"])
    }

    // MARK: - Daily limits

    @Test func aLimitWritesTheHostsFileWhenItsBudgetIsUsedUp() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 1, to: coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"], "nobody measures usage yet")

        let measuring = try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        #expect(measuring.isUsageMeasured)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)

        let almost = try await harness.use([limit], for: 59, with: coordinator)
        #expect(almost.limits.first?.usedSeconds == 59)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        let writesBefore = harness.hostsFileChanges.values.count

        harness.clock.pass(1)
        let (reached, health) = try await harness.exchange(
            .reportUsage(limitIDs: [limit], measurement: .measuring), with: coordinator
        )
        #expect(reached.limits.first?.isUsedUp == true)
        #expect(reached.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: limit)])
        #expect(health == .healthy)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
        #expect(harness.hostsFileChanges.values.count == writesBefore + 1)

        try await harness.use([limit], for: 30, with: coordinator)
        #expect(harness.hostsFileChanges.values.count == writesBefore + 1, "a used-up limit is not written again")
    }

    @Test func aUsedUpLimitLeavesTheHostsFileAtMidnight() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 1, to: coordinator)
        try await harness.use([limit], for: 60, with: coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        harness.clock.passUntilMidnight()
        await coordinator.tick()
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(try await harness.send(.status, to: coordinator).limits.first?.usedSeconds == 0)
    }

    @Test func limitedSitesGoIntoTheHostsFileWhileTheAppIsSilent() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        _ = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)

        await harness.tick(coordinator, times: 10)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts, "ten seconds are within the allowance")
        await harness.tick(coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        // Asking for the picture is a sign of life, but says nothing about usage.
        let silent = try await harness.send(.status, to: coordinator)
        #expect(!silent.isUsageMeasured)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        let back = try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        #expect(back.isUsageMeasured)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func limitedSitesGoIntoTheHostsFileWhileTheAppCannotReadABrowser() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.use([limit], for: 5, with: coordinator)

        // Twenty seconds in which the app reports every second that it is interrupted,
        // as it does while a browser that timed out is left alone.
        var blockedAfter: [Int] = []
        for second in 1...20 {
            harness.clock.pass(1)
            let picture = try await harness.send(
                .reportUsage(limitIDs: [limit], measurement: .interrupted), to: coordinator
            )
            await coordinator.tick()
            if !picture.isUsageMeasured {
                blockedAfter.append(second)
                #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
            } else {
                #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
            }
        }
        #expect(blockedAfter == Array(11...20), "the allowance is ten seconds, whatever the app's own pause is")
        #expect(harness.appRestarts.values.isEmpty, "the app is alive: it is not restarted for this")

        harness.clock.pass(1)
        let back = try await harness.send(.reportUsage(limitIDs: [limit], measurement: .measuring), to: coordinator)
        #expect(back.isUsageMeasured)
        #expect(back.limits.first?.usedSeconds == 5 + PolicyLimits.longestCreditedUsageGap)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func limitedSitesGoIntoTheHostsFileAtOnceWhileABrowserThatCannotBeReadIsInFront() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.use([limit], for: 5, with: coordinator)
        let writesBefore = harness.hostsFileChanges.values.count

        harness.clock.pass(1)
        let blocked = try await harness.send(.reportUsage(limitIDs: [], measurement: .unmeasurable), to: coordinator)
        #expect(!blocked.isUsageMeasured, "in the answer to the very first report")
        #expect(blocked.activeBlocks.sources.map(\.reason) == [.usageUnmeasured(limitID: limit)])
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
        #expect(harness.hostsFileChanges.values.count == writesBefore + 1)

        // More of the same rewrites nothing.
        for _ in 0..<5 {
            harness.clock.pass(1)
            try await harness.send(.reportUsage(limitIDs: [], measurement: .unmeasurable), to: coordinator)
            await coordinator.tick()
        }
        #expect(harness.hostsFileChanges.values.count == writesBefore + 1)

        harness.clock.pass(1)
        let back = try await harness.send(.reportUsage(limitIDs: [limit], measurement: .measuring), to: coordinator)
        #expect(back.isUsageMeasured)
        #expect(back.limits.first?.usedSeconds == 6, "only the second after the last unmeasurable report")
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(harness.hostsFileChanges.values.count == writesBefore + 2)
        #expect(harness.appRestarts.values.isEmpty)
    }

    @Test func switchingToAndFromABrowserThatCannotBeReadRewritesTheHostsFileOnlyWhenTheBlockChanges() async throws {
        // The cost of the block at once: every switch is a rewrite and a DNS flush, but
        // reports that change nothing about the block write nothing.
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let reddit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.use([], for: 1, with: coordinator)
        let writesBefore = harness.hostsFileChanges.values.count

        for _ in 0..<4 {
            for _ in 0..<2 {
                harness.clock.pass(1)
                try await harness.send(.reportUsage(limitIDs: [], measurement: .unmeasurable), to: coordinator)
            }
            #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
            for _ in 0..<2 {
                harness.clock.pass(1)
                try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
            }
            #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        }
        #expect(harness.hostsFileChanges.values.count == writesBefore + 8, "one write each way per switch")
        #expect(
            try await harness.send(.status, to: coordinator).limits.first { $0.limit.id == reddit }?.usedSeconds == 0
        )
    }

    @Test func anAppThatLeavesWhileMeasuringBlocksLimitedSitesAtOnce() async throws {
        // Cmd-Q, Force Quit or a crash: nothing measures any more, and waiting the
        // allowance gave about 9 s of free Firefox per quit.
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.use([limit], for: 5, with: coordinator)
        _ = await coordinator.handle(.reportUsage(limitIDs: [limit], measurement: .measuring), fromClient: 7)

        harness.clock.pass(0.5)
        await coordinator.clientLeft(7)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
        await harness.tick(coordinator, times: 3)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])

        // The app launchd started again measures, and only its own time is charged.
        let back = try await harness.send(.reportUsage(limitIDs: [limit], measurement: .measuring), to: coordinator)
        #expect(back.isUsageMeasured)
        #expect(back.limits.first?.usedSeconds == 8, "not the half second before the app left, nor anything after")
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(harness.appRestarts.values.isEmpty)
    }

    @Test func anAppThatLeavesWhileNotMeasuringChangesNothing() async throws {
        // Another login session's copy reports "interrupted"; its leaving is no news. Nor is
        // that of a client that never reported usage, or of one that left already.
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        _ = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        _ = await coordinator.handle(.reportUsage(limitIDs: [], measurement: .interrupted), fromClient: 1)
        _ = await coordinator.handle(.reportUsage(limitIDs: [], measurement: .measuring), fromClient: 2)
        _ = await coordinator.handle(.status, fromClient: 3)
        #expect(await coordinator.reportingClientCount == 2)

        for client: UInt64 in [1, 3, 4] {
            await coordinator.clientLeft(client)
        }
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(try await harness.send(.status, to: coordinator).isUsageMeasured)
        #expect(await coordinator.reportingClientCount == 1)

        // Its latest report is what counts: client 2 said "interrupted" after "measuring".
        _ = await coordinator.handle(.reportUsage(limitIDs: [], measurement: .interrupted), fromClient: 2)
        await coordinator.clientLeft(2)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(await coordinator.reportingClientCount == 0)
    }

    @Test func anUnmeasurableSpellThatStartedInSilenceSurvivesARestartBeforeAnySave() async throws {
        // The flag set by an unmeasurable report while the app had already been silent
        // causes no event, so it waits for the regular save. A restart before that still
        // keeps limited sites blocked: what was saved already says "not measured", and the
        // restart moves the last report forward only by the time the daemon was down.
        let first = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        _ = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: first)
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: first)
        await harness.tick(first, times: 11)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
        for _ in 0..<20 {
            harness.clock.pass(1)
            try await harness.send(.reportUsage(limitIDs: [], measurement: .unmeasurable), to: first)
        }
        let writesBefore = harness.hostsFileChanges.values.count

        for gap in [2.0, 6, 30] {
            harness.clock.pass(gap)
            let second = try await harness.makeCoordinator()
            #expect(!(try await harness.send(.status, to: second).isUsageMeasured), "after \(gap) s down")
            #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
        }
        #expect(harness.hostsFileChanges.values.count == writesBefore)
    }

    @Test func aMacThatSleptDoesNotBlockLimitedSitesOnWaking() async throws {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        try await harness.use([limit], for: 20, with: coordinator)

        // The lid was closed for two hours; the app needs a few seconds to report again.
        harness.clock.pass(2 * hour)
        await harness.tick(coordinator, times: 5)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        let awake = try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        #expect(awake.isUsageMeasured)
        #expect(awake.limits.first?.usedSeconds == 20, "the time asleep is not charged")
        #expect(try await harness.use([limit], for: 5, with: coordinator).limits.first?.usedSeconds == 25)
    }

    @Test func usageThatOnlyAccruesIsSavedByTheRegularSaveAndSurvivesARestart() async throws {
        let first = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: first)
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: first)
        let afterSetup = try Data(contentsOf: harness.stateFile)

        try await harness.use([limit], for: 59, with: first)
        #expect(try Data(contentsOf: harness.stateFile) == afterSetup, "no save for every second of usage")
        try await harness.use([limit], for: 1, with: first)

        harness.clock.reboot(after: 20 * minute)
        let second = try await harness.makeCoordinator()
        let snapshot = try await harness.send(.status, to: second)
        #expect(snapshot.limits.first?.usedSeconds == 60)
        #expect(snapshot.isUsageMeasured, "the time the Mac was off is not silence")
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    // MARK: - The preset

    @Test func thePresetNamesGoIntoTheHostsFileOnlyWhileItIsOn() async throws {
        let preset = [try Fixture.domain("preset-one.example"), try Fixture.domain("preset-two.example")]
        let coordinator = try await harness.makeCoordinator(adultPresetNames: preset)
        #expect(try harness.blockedNamesInHostsFile().isEmpty)

        try await harness.send(.submit(change: .setAdultPreset(enabled: true)), to: coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["preset-one.example", "preset-two.example"])
    }

    @Test func reportsAPresetThatIsOnWhileItsListIsGone() async throws {
        let withList = try await harness.makeCoordinator(adultPresetNames: [try Fixture.domain("example.org")])
        try await harness.send(.submit(change: .setAdultPreset(enabled: true)), to: withList)
        #expect(harness.reported { $0 == .adultPresetListMissing }.isEmpty)

        _ = try await harness.makeCoordinator()
        #expect(harness.reported { $0 == .adultPresetListMissing }.count == 1)
        #expect(try harness.blockedNamesInHostsFile().isEmpty)
    }

    // MARK: - The app

    @Test func restartsTheAppAfterItWentSilent() async throws {
        let coordinator = try await harness.makeCoordinator()
        await harness.tick(coordinator, times: 10)
        try await harness.send(.status, to: coordinator)
        await harness.tick(coordinator, times: 14)
        #expect(harness.appRestarts.values.isEmpty, "14 seconds of silence are within the allowance")

        await harness.tick(coordinator, times: 2)
        #expect(harness.appRestarts.values.count == 1)

        await harness.tick(coordinator, times: 50)
        #expect(harness.appRestarts.values.count == 1, "the restarted app gets a minute")
        await harness.tick(coordinator, times: 15)
        #expect(harness.appRestarts.values.count == 2, "still silent: restarted again")
    }

    @Test func anAppThatCameBackAndWentSilentAgainIsRestartedWithoutThePause() async throws {
        let coordinator = try await harness.makeCoordinator()
        await harness.tick(coordinator, times: 16)
        #expect(harness.appRestarts.values.count == 1)

        // The restart worked: the app asks again, then is stopped once more.
        await harness.tick(coordinator, times: 2)
        try await harness.send(.status, to: coordinator)
        await harness.tick(coordinator, times: 16)
        #expect(harness.appRestarts.values.count == 2)
    }

    @Test func sleepIsNotSilence() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(.status, to: coordinator)
        // The lid was closed for eight hours: neither the daemon nor the app ran.
        harness.clock.pass(8 * hour)
        await harness.tick(coordinator, times: 10)
        #expect(harness.appRestarts.values.isEmpty)

        await harness.tick(coordinator, times: 6)
        #expect(harness.appRestarts.values.count == 1, "awake and silent for 15 seconds")
    }

    @Test func anAppThatKeepsAskingIsLeftAlone() async throws {
        let coordinator = try await harness.makeCoordinator()
        for _ in 0..<40 {
            await harness.tick(coordinator, times: 5)
            try await harness.send(.status, to: coordinator)
        }
        #expect(harness.appRestarts.values.isEmpty)
    }

    @Test func aRefusedRequestStillCountsAsASignOfLife() async throws {
        let coordinator = try await harness.makeCoordinator()
        for _ in 0..<10 {
            await harness.tick(coordinator, times: 5)
            _ = await coordinator.handle(.requestSessionEnd)
        }
        #expect(harness.appRestarts.values.isEmpty)
    }

    @Test func refusesToSwitchOnAPresetThatHasNoSites() async throws {
        let coordinator = try await harness.makeCoordinator()
        let reply = await coordinator.handle(.submit(change: .setAdultPreset(enabled: true)))
        #expect(reply == .refused(error: .adultPresetUnavailable))
        #expect(try await harness.send(.status, to: coordinator).isAdultPresetEnabled == false)
    }

    // MARK: - Tampering with the hosts file

    @Test func repairsTheHostsFileOnTheNextTick() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        let enforced = try harness.hostsText()

        try harness.writeHosts(CoordinatorHarness.originalHosts)
        await harness.tick(coordinator)

        #expect(try harness.hostsText() == enforced)
        #expect(harness.hostsFileChanges.values.count == 2)
    }

    @Test func doesNotRewriteAnUntouchedHostsFile() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        let enforcer = HostsFileEnforcer(fileURL: harness.hostsFile)
        let fingerprint = enforcer.fingerprint()

        await harness.tick(coordinator, times: 5)
        #expect(enforcer.fingerprint() == fingerprint)
        #expect(harness.hostsFileChanges.values.count == 1)
    }

    @Test func repairsAnEditThatKeptTheSizeAndRestoredTheModificationTime() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        await harness.tick(coordinator)
        let enforced = try harness.hostsText()
        let modified = try #require(
            try FileManager.default.attributesOfItem(atPath: harness.hostsFile.path)[.modificationDate] as? Date
        )

        // Same length, edited in place (same inode), modification time put back.
        let handle = try FileHandle(forWritingTo: harness.hostsFile)
        try handle.write(
            contentsOf: Data(enforced.replacingOccurrences(of: "0.0.0.0 x.com", with: "0.0.0.0 y.com").utf8)
        )
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: harness.hostsFile.path)

        await harness.tick(coordinator)
        #expect(try harness.hostsText() == enforced)
    }

    @Test func replacesASymlinkWithARealFile() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        await harness.tick(coordinator)
        let enforced = try harness.hostsText()

        let userCopy = harness.directory.file("user-owned-copy")
        try FileManager.default.moveItem(at: harness.hostsFile, to: userCopy)
        try FileManager.default.createSymbolicLink(at: harness.hostsFile, withDestinationURL: userCopy)
        await harness.tick(coordinator)

        let type = try FileManager.default.attributesOfItem(atPath: harness.hostsFile.path)[.type] as? FileAttributeType
        #expect(type == .typeRegular)
        #expect(try harness.hostsText() == enforced)
    }

    @Test func repairsAFileThatIsNotValidText() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        await harness.tick(coordinator)

        let strayBytes = Data([0x23, 0x20, 0xFF, 0xFE, 0x0A])
        try (Data(CoordinatorHarness.originalHosts.utf8) + strayBytes).write(to: harness.hostsFile)
        await harness.tick(coordinator)

        let repaired = try Data(contentsOf: harness.hostsFile)
        #expect(repaired.starts(with: Data(CoordinatorHarness.originalHosts.utf8) + strayBytes))
        #expect(String(decoding: repaired, as: UTF8.self).contains("0.0.0.0 x.com\n"))
        #expect(harness.reported { if case .hostsFileNotEnforced = $0 { true } else { false } }.isEmpty)
    }

    // MARK: - Restarting

    @Test func aRestartAfterARebootCarriesOnWhereItStopped() async throws {
        let first = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: first)
        try await harness.send(.startSession(listIDs: [social], duration: 50 * minute, strictness: .locked), to: first)

        harness.clock.reboot(after: 20 * minute)
        let second = try await harness.makeCoordinator()
        let snapshot = try await harness.send(.status, to: second)

        #expect(snapshot.session?.remaining(at: harness.clock.wallTime) == 30 * minute)
        #expect(snapshot.session?.strictness == .locked)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
    }

    @Test func aRestartWithinTheSameBootCarriesOnToo() async throws {
        let first = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: first)
        try await harness.send(.startSession(listIDs: [social], duration: 50 * minute, strictness: .locked), to: first)

        harness.clock.pass(20 * minute)
        let second = try await harness.makeCoordinator()
        let snapshot = try await harness.send(.status, to: second)
        #expect(snapshot.session?.remaining(at: harness.clock.wallTime) == 30 * minute)
    }

    @Test func aSessionThatEndedWhileTheDaemonWasDownIsCleanedUpAtStart() async throws {
        let first = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: first)
        try await harness.send(.startSession(listIDs: [social], duration: 5 * minute, strictness: .locked), to: first)

        harness.clock.reboot(after: 1 * hour)
        _ = try await harness.makeCoordinator()
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func aQueuedChangeThatCameDueWhileTheDaemonWasDownAppliesAtStart() async throws {
        let first = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: first)
        try await harness.send(
            .submit(change: .removeRule(rule: try Fixture.rule("x.com"), from: .alwaysOnList)), to: first
        )

        harness.clock.reboot(after: 25 * hour)
        let second = try await harness.makeCoordinator()
        let snapshot = try await harness.send(.status, to: second)

        #expect(snapshot.alwaysOnRules.isEmpty)
        #expect(snapshot.pendingChanges.isEmpty)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func savesRegularlyEvenWhenNothingHappens() async throws {
        let coordinator = try await harness.makeCoordinator()
        let afterStart = try Data(contentsOf: harness.stateFile)

        await harness.tick(coordinator, times: 59)
        #expect(try Data(contentsOf: harness.stateFile) == afterStart)
        await harness.tick(coordinator)
        #expect(try Data(contentsOf: harness.stateFile) != afterStart)
    }

    @Test func savingNowKeepsUsageThatTheRegularSaveHasNotWrittenYet() async throws {
        // A planned stop (launchd's SIGTERM) saves first, so it loses no counted usage.
        let first = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        let limit = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: first)
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: first)
        let afterSetup = try Data(contentsOf: harness.stateFile)
        try await harness.use([limit], for: 20, with: first)
        #expect(try Data(contentsOf: harness.stateFile) == afterSetup)

        await first.saveNow()
        #expect(try Data(contentsOf: harness.stateFile) != afterSetup)
        #expect(try await harness.exchange(.status, with: first).health == .healthy)

        harness.clock.reboot(after: 20 * minute)
        let second = try await harness.makeCoordinator()
        #expect(try await harness.send(.status, to: second).limits.first?.usedSeconds == 20)
    }

    @Test func savingNowChangesNothingInTheState() async throws {
        let coordinator = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: coordinator)
        let before = try await harness.send(.status, to: coordinator)
        let writesBefore = harness.hostsFileChanges.values.count

        await coordinator.saveNow()
        #expect(try await harness.send(.status, to: coordinator) == before)
        #expect(harness.hostsFileChanges.values.count == writesBefore)
    }

    // MARK: - When the state cannot be trusted

    @Test func usesTheBackupWhenTheStateFileIsDamaged() async throws {
        let first = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: first)
        try Data("damaged".utf8).write(to: harness.stateFile)

        let second = try await harness.makeCoordinator()
        #expect(try await harness.send(.status, to: second).alwaysOnRules == [try Fixture.rule("x.com")])
        #expect(harness.reported { if case .stateRecoveredFromBackup = $0 { true } else { false } }.count == 1)
    }

    @Test func holdsWhatIsBlockedWhenTheStateIsUnreadable() async throws {
        let first = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: first)
        let enforced = try harness.hostsText()
        try harness.damageBothStateFiles()

        let second = try await harness.makeCoordinator()
        #expect(await harness.isUnavailable(second))
        #expect(try harness.hostsText() == enforced)
        #expect(try String(contentsOf: harness.stateFile, encoding: .utf8) == "damaged")

        // A planned stop must not replace the unreadable files with the empty placeholder.
        await second.saveNow()
        #expect(try String(contentsOf: harness.stateFile, encoding: .utf8) == "damaged")
        #expect(try String(contentsOf: harness.backupFile, encoding: .utf8) == "damaged")

        // Still repairs tampering while it cannot read its state.
        try harness.writeHosts(CoordinatorHarness.originalHosts)
        await harness.tick(second)
        #expect(try harness.hostsText() == enforced)
        #expect(harness.reported { if case .stateUnreadable = $0 { true } else { false } }.count == 1)
    }

    @Test func recoversByItselfOnceTheStateIsReadableAgain() async throws {
        let first = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: first)
        let goodState = try Data(contentsOf: harness.stateFile)
        try harness.damageBothStateFiles()

        let second = try await harness.makeCoordinator()
        #expect(await harness.isUnavailable(second))

        try goodState.write(to: harness.stateFile)
        await harness.tick(second, times: 29)
        #expect(await harness.isUnavailable(second))
        await harness.tick(second)
        #expect(try await harness.send(.status, to: second).alwaysOnRules == [try Fixture.rule("x.com")])
    }

    @Test func treatsMissingStateAsLostWhenTheHostsFileStillHasBlocks() async throws {
        let first = try await harness.makeCoordinator()
        try await harness.send(try alwaysOnX, to: first)
        let enforced = try harness.hostsText()
        try FileManager.default.removeItem(at: harness.stateDirectory)

        let second = try await harness.makeCoordinator()
        #expect(await harness.isUnavailable(second))
        #expect(try harness.hostsText() == enforced)
        #expect(harness.problems.values.contains(.stateMissingWhileHostsFileHasBlocks))
        #expect(!FileManager.default.fileExists(atPath: harness.stateFile.path))
    }

    // MARK: - Problems

    @Test func saysSoWhenAChangeCouldNotBeSaved() async throws {
        let coordinator = try await harness.makeCoordinator()
        try harness.blockSaving()

        let (snapshot, health) = try await harness.exchange(try alwaysOnX, with: coordinator)
        #expect(snapshot.alwaysOnRules.count == 1)
        #expect(health == DaemonHealth(isStateSaved: false, isHostsFileEnforced: true))

        await harness.tick(coordinator, times: 5)
        let saveProblems = harness.reported { if case .stateNotSaved = $0 { true } else { false } }
        #expect(saveProblems.count == 1, "\(saveProblems)")

        try harness.unblockSaving()
        await harness.tick(coordinator)
        #expect(try await harness.exchange(.status, with: coordinator).health == .healthy)
        let restarted = try await harness.makeCoordinator()
        #expect(try await harness.send(.status, to: restarted).alwaysOnRules.count == 1)
    }

    @Test func saysSoWhenTheHostsFileCannotBeWritten() async throws {
        let coordinator = try await harness.makeCoordinator()
        try FileManager.default.removeItem(at: harness.hostsFile)
        try FileManager.default.createDirectory(at: harness.hostsFile, withIntermediateDirectories: false)

        let health = try await harness.exchange(try alwaysOnX, with: coordinator).health
        #expect(health == DaemonHealth(isStateSaved: true, isHostsFileEnforced: false))
        await harness.tick(coordinator, times: 3)
        #expect(harness.reported { if case .hostsFileNotEnforced = $0 { true } else { false } }.count == 1)

        try FileManager.default.removeItem(at: harness.hostsFile)
        await harness.tick(coordinator)
        #expect(try harness.blockedNamesInHostsFile() == ["www.x.com", "x.com"])
        #expect(try await harness.exchange(.status, with: coordinator).health == .healthy)
    }

    @Test func doesNothingWhileTheClockCannotBeRead() async throws {
        let coordinator = try await harness.makeCoordinator()
        let social = try await harness.addList("Social", sites: "reddit.com", to: coordinator)
        try await harness.send(
            .startSession(listIDs: [social], duration: 10 * minute, strictness: .locked), to: coordinator
        )

        harness.clock.setBroken(true)
        await harness.tick(coordinator, times: 3)
        #expect(await harness.isUnavailable(coordinator))
        #expect(harness.reported { if case .clockUnavailable = $0 { true } else { false } }.count == 1)

        harness.clock.setBroken(false)
        await harness.tick(coordinator)
        let session = try #require(try await harness.send(.status, to: coordinator).session)
        let remaining = session.remaining(at: harness.clock.wallTime)
        #expect(remaining == 10 * minute - 4)
        #expect(try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"])
    }
}
