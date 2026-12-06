import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// Daily limits as changes: what applies at once, what waits, and what is refused.
/// How usage is counted is in `UsageTests`.
@Suite struct LimitTests {
    private var scenario = Scenario()

    /// A 30-minute limit on youtube.com, with the app measuring. Starts on a Monday noon,
    /// far from midnight.
    private mutating func youtubeLimit() throws -> UUID {
        scenario.pass(until: .monday, 12)
        let limit = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        scenario.reportUsage()
        return limit
    }

    private func youtube(_ minutes: Int, name: String = "YouTube") throws -> LimitDefinition {
        try Fixture.youtubeLimit(minutes: minutes, name: name)
    }

    private func definition(_ id: UUID) throws -> LimitDefinition {
        try #require(scenario.state.configuration.limits.first { $0.id == id }).definition
    }

    // MARK: - Blocking more is instant

    @Test mutating func addingALimitIsInstant() throws {
        let added = try youtube(30, name: "  YouTube  ")
        #expect(
            try scenario.submit(.addLimit(definition: added)) == [.changeApplied(change: .addLimit(definition: added))]
        )
        let limit = try #require(scenario.snapshot.limits.first)
        #expect(limit.limit.definition == (try youtube(30)), "the name is stored trimmed")
        #expect(limit.usedSeconds == 0)
        #expect(!limit.isUsedUp)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func loweringALimitIsInstant() throws {
        let limit = try youtubeLimit()
        let lower = try youtube(15)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: lower)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: lower)),
        ])
        #expect(try definition(limit) == lower)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func loweringALimitBelowWhatWasUsedBlocksAtOnce() throws {
        let limit = try youtubeLimit()
        scenario.use([limit], for: 120)
        #expect(scenario.blockedNames.isEmpty)

        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(1)))
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"])
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: limit)])
        #expect(scenario.snapshot.limits.first?.isUsedUp == true)
        #expect(scenario.usedSeconds(of: limit) == 120, "what was really used is kept")

        // Raising it again is a loosening like any other: it waits, and the site stays blocked.
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(30)))
        #expect(scenario.snapshot.pendingChanges.count == 1)
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"])
    }

    // MARK: - Blocking less waits

    @Test mutating func raisingALimitWaitsOutTheCooldown() throws {
        let limit = try youtubeLimit()
        let higher = try youtube(45)
        let events = try scenario.submit(.updateLimit(limitID: limit, definition: higher))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(pending.change == .updateLimit(limitID: limit, definition: higher))
        #expect(pending.remaining(at: scenario.clock.wallTime) == 24 * hour)
        #expect(try definition(limit).minutesPerDay == 30)

        scenario.pass(23 * hour)
        #expect(try definition(limit).minutesPerDay == 30, "still the old budget while the change waits")
        #expect(
            scenario.pass(1 * hour).contains(.changeApplied(change: .updateLimit(limitID: limit, definition: higher)))
        )
        #expect(try definition(limit) == higher)
    }

    @Test mutating func aUsedUpLimitStaysBlockedWhileItsRaiseWaits() throws {
        scenario.pass(until: .monday, 12)
        let limit = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 1)
        scenario.reportUsage()
        scenario.use([limit], for: 60)
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(45)))
        scenario.use(for: 3_600)
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"])
    }

    @Test mutating func aQueuedRaiseCanBeCancelled() throws {
        let limit = try youtubeLimit()
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(45)))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))

        #expect(try scenario.cancelPendingChange(pending.id) == [.changeCancelled(pendingChangeID: pending.id)])
        scenario.pass(48 * hour)
        #expect(try definition(limit).minutesPerDay == 30, "the cancelled raise never happened")
    }

    @Test mutating func loweringALimitWithdrawsItsQueuedRaise() throws {
        let limit = try youtubeLimit()
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(45)))
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(20)))
        #expect(scenario.snapshot.pendingChanges.isEmpty, "the newest wish about the same limit wins")
        scenario.pass(48 * hour)
        #expect(try definition(limit).minutesPerDay == 20)
    }

    @Test mutating func deletingALimitWaitsAndCanBeCancelled() throws {
        let limit = try youtubeLimit()
        let events = try scenario.submit(.deleteLimit(limitID: limit))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(scenario.snapshot.limits.count == 1)

        try scenario.cancelPendingChange(pending.id)
        scenario.pass(48 * hour)
        #expect(scenario.snapshot.limits.map(\.id) == [limit], "the cancelled deletion never happened")
    }

    @Test mutating func aDeletionThatComesDueTakesTheLimitAndItsUsageAway() throws {
        let limit = try youtubeLimit()
        scenario.use([limit], for: 30 * 60)
        #expect(!scenario.blockedNames.isEmpty)
        try scenario.submit(.deleteLimit(limitID: limit))

        // Set the clocks so the day does not change before the deletion comes due.
        scenario.clock.utcOffset -= 13 * Int(hour)
        #expect(scenario.pass(24 * hour) == [.changeApplied(change: .deleteLimit(limitID: limit))])
        #expect(scenario.snapshot.limits.isEmpty)
        #expect(scenario.state.usage.entries.isEmpty)
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func aChangedSubjectWaitsEvenWithFewerMinutes() throws {
        let limit = try youtubeLimit()
        let news = try scenario.addList("News", sites: "youtube.com", "reddit.com")

        try scenario.submit(
            .updateLimit(limitID: limit, definition: try Fixture.limit("YouTube", site: "x.com", minutes: 30))
        )
        #expect(scenario.snapshot.pendingChanges.count == 1)
        #expect(try definition(limit) == (try youtube(30)))

        // Also when it reads as stricter: a list that contains the site, and fewer minutes.
        try scenario.submit(.updateLimit(limitID: limit, definition: Fixture.limit("YouTube", list: news, minutes: 5)))
        #expect(scenario.snapshot.pendingChanges.count == 1)
        #expect(try definition(limit) == (try youtube(30)))

        scenario.pass(24 * hour)
        #expect(try definition(limit).subject == .list(listID: news))
    }

    @Test mutating func todaysUsageStaysWithTheLimitWhenItsSubjectChanges() throws {
        // A cooldown of one hour, so the change comes due on the day the usage is from.
        try scenario.submit(.setLooseningCooldown(seconds: 1 * hour))
        scenario.pass(24 * hour)
        let limit = try youtubeLimit()
        scenario.use([limit], for: 30 * 60)
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"])

        let moved = try Fixture.limit("YouTube", site: "x.com", minutes: 30)
        try scenario.submit(.updateLimit(limitID: limit, definition: moved))
        #expect(scenario.use(for: 3_600) == [.changeApplied(change: .updateLimit(limitID: limit, definition: moved))])
        #expect(scenario.usedSeconds(of: limit) == 30 * minute)
        #expect(scenario.blockedNames == ["www.x.com", "x.com"], "the new site starts with the budget used up")
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.dailyLimit(limitID: limit)])
    }

    @Test mutating func renamingALimitIsInstantAndNotALoosening() throws {
        let limit = try youtubeLimit()
        let renamed = try youtube(30, name: "  Video  ")
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: renamed)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: renamed)),
        ])
        #expect(try definition(limit).name == "Video")
        #expect(scenario.snapshot.pendingChanges.isEmpty)
        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.updateLimit(limitID: limit, definition: renamed))
        }
    }

    @Test mutating func aRenameThatAlsoRaisesWaitsAsAWhole() throws {
        let limit = try youtubeLimit()
        try scenario.submit(.updateLimit(limitID: limit, definition: try youtube(45, name: "Video")))
        #expect(try definition(limit) == (try youtube(30)))
        #expect(scenario.snapshot.pendingChanges.count == 1)
    }

    // MARK: - Lists

    @Test mutating func aListLimitBlocksEverySiteOfTheListAndFollowsIt() throws {
        scenario.pass(until: .monday, 12)
        let news = try scenario.addList("News", sites: "reddit.com", "example.org")
        let limit = try scenario.addLimit("News", list: news, minutes: 1)
        scenario.reportUsage()
        #expect(scenario.blockedNames.isEmpty)

        // One budget for the whole list: the app reports the limit whichever site is open.
        #expect(scenario.use([limit], for: 60) == [.limitReached(limitID: limit)])
        #expect(scenario.state.usage.entries.count == 1)
        #expect(Set(scenario.blockedNames) == ["reddit.com", "www.reddit.com", "example.org", "www.example.org"])

        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .list(listID: news)))
        #expect(scenario.blockedNames.contains("x.com"), "a site added to the list is under the limit at once")
        #expect(scenario.activeBlocks.sources == [
            .init(reason: .dailyLimit(limitID: limit), rules: try #require(scenario.snapshot.lists.first).rules),
        ])
    }

    @Test mutating func takingASiteOffALimitedListStillWaitsItsCooldown() throws {
        scenario.pass(until: .monday, 12)
        let news = try scenario.addList("News", sites: "reddit.com", "example.org")
        let limit = try scenario.addLimit("News", list: news, minutes: 1)
        scenario.reportUsage()
        scenario.use([limit], for: 60)

        try scenario.submit(.removeRule(rule: try Fixture.rule("reddit.com"), from: .list(listID: news)))
        scenario.use(for: 3_600)
        #expect(scenario.blockedNames.contains("reddit.com"))
    }

    @Test mutating func deletingTheListDeletesItsLimit() throws {
        let youtube = try youtubeLimit()
        let news = try scenario.addList("News", sites: "reddit.com")
        let limit = try scenario.addLimit("News", list: news, minutes: 20)
        scenario.use([limit], for: 30)

        try scenario.submit(.deleteList(listID: news))
        #expect(
            scenario.snapshot.limits.map(\.id) == [youtube, limit], "a list with sites waits, and so does its limit"
        )

        scenario.clock.utcOffset -= 13 * Int(hour)
        #expect(scenario.pass(24 * hour) == [.changeApplied(change: .deleteList(listID: news))])
        #expect(scenario.snapshot.limits.map(\.id) == [youtube])
        #expect(scenario.state.usage.entries.isEmpty)
    }

    @Test mutating func aLimitOnAnEmptyListGoesAtOnce() throws {
        let empty = try scenario.addList("Later")
        let limit = try scenario.addLimit("Later", list: empty, minutes: 20)
        #expect(scenario.blockedNames.isEmpty, "nothing to block, measured or not")

        #expect(
            try scenario.submit(.deleteLimit(limitID: limit)) == [.changeApplied(change: .deleteLimit(limitID: limit))]
        )
        #expect(scenario.snapshot.limits.isEmpty)

        _ = try scenario.addLimit("Later", list: empty, minutes: 20)
        try scenario.submit(.deleteList(listID: empty))
        #expect(scenario.snapshot.limits.isEmpty)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func aQueuedMoveToAListThatWasDeletedMeanwhileIsDropped() throws {
        let limit = try youtubeLimit()
        let later = try scenario.addList("Later")
        try scenario.submit(.updateLimit(limitID: limit, definition: Fixture.limit("Later", list: later, minutes: 30)))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        try scenario.submit(.deleteList(listID: later))

        #expect(scenario.pass(24 * hour).contains(.changeDropped(pendingChangeID: pending.id)))
        #expect(try definition(limit) == (try youtube(30)), "the limit keeps covering what it covered")
    }

    @Test mutating func deletingALimitWithdrawsItsQueuedRaise() throws {
        let news = try scenario.addList("News")
        let limit = try scenario.addLimit("News", list: news, minutes: 20)
        try scenario.submit(.updateLimit(limitID: limit, definition: Fixture.limit("News", list: news, minutes: 40)))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        try scenario.submit(.deleteLimit(limitID: limit))
        #expect(scenario.snapshot.pendingChanges.isEmpty, "the deletion replaced the queued raise")
        #expect(throws: PolicyError.unknownPendingChange(id: pending.id)) {
            try scenario.cancelPendingChange(pending.id)
        }
    }

    @Test mutating func aQueuedRaiseOfALimitThatWentWithItsListIsDropped() throws {
        scenario.pass(until: .monday, 12)
        let news = try scenario.addList("News", sites: "reddit.com")
        let limit = try scenario.addLimit("News", list: news, minutes: 20)
        try scenario.submit(.deleteList(listID: news))
        scenario.pass(1 * hour)
        try scenario.submit(.updateLimit(limitID: limit, definition: Fixture.limit("News", list: news, minutes: 40)))
        let raise = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))

        #expect(scenario.pass(23 * hour) == [.changeApplied(change: .deleteList(listID: news))])
        #expect(scenario.pass(1 * hour) == [.changeDropped(pendingChangeID: raise.id)])
        #expect(scenario.snapshot.limits.isEmpty)
    }

    // MARK: - Lists plus sites

    /// A 30-minute limit on the Video list (youtube.com) plus x.com, with the app measuring.
    private mutating func mixedLimit() throws -> (limit: UUID, video: UUID) {
        scenario.pass(until: .monday, 12)
        let video = try scenario.addList("Video", sites: "youtube.com")
        let limit = try scenario.addLimit("Mixed", lists: [video], sites: ["x.com"], minutes: 30)
        scenario.reportUsage()
        return (limit, video)
    }

    @Test mutating func aMixedLimitBlocksItsListsAndItsOwnSitesOnceUsedUp() throws {
        let (limit, _) = try mixedLimit()
        scenario.use([limit], for: 30 * 60)
        #expect(scenario.blockedNames == ["www.x.com", "www.youtube.com", "x.com", "youtube.com"])
    }

    @Test mutating func addingASiteToALimitIsInstant() throws {
        let (limit, video) = try mixedLimit()
        let more = try Fixture.limit("Mixed", lists: [video], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: more)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: more)),
        ])
        #expect(try definition(limit) == more)

        let news = try scenario.addList("News", sites: "example.org")
        let moreLists = try Fixture.limit("Mixed", lists: [video, news], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: moreLists)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: moreLists)),
        ])
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func removingASiteFromALimitWaits() throws {
        let (limit, video) = try mixedLimit()
        let before = try definition(limit)
        let events = try scenario.submit(
            .updateLimit(limitID: limit, definition: try Fixture.limit("Mixed", lists: [video], sites: [], minutes: 30))
        )
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(try definition(limit) == before)

        scenario.pass(24 * hour)
        #expect(try definition(limit).subject == .listsAndSites(listIDs: [video], rules: []))
    }

    @Test mutating func removingAListFromALimitWaits() throws {
        let (limit, _) = try mixedLimit()
        try scenario.submit(.updateLimit(
            limitID: limit, definition: try Fixture.limit("Mixed", lists: [], sites: ["x.com"], minutes: 30)
        ))
        #expect(scenario.snapshot.pendingChanges.count == 1)
    }

    @Test mutating func turningAListLimitIntoItsMixedFormIsNeutral() throws {
        scenario.pass(until: .monday, 12)
        let news = try scenario.addList("News", sites: "reddit.com")
        let limit = try scenario.addLimit("News", list: news, minutes: 20)
        let mixed = try Fixture.limit("News", lists: [news], sites: [], minutes: 20)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: mixed)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: mixed)),
        ])
        #expect(try definition(limit) == mixed)
        #expect(scenario.snapshot.pendingChanges.isEmpty, "no cooldown")
    }

    @Test mutating func turningASiteLimitIntoItsMixedFormIsNeutral() throws {
        let limit = try youtubeLimit()
        let mixed = try Fixture.limit("YouTube", lists: [], sites: ["youtube.com"], minutes: 30)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: mixed)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: mixed)),
        ])
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func ownSitesAreStoredOnceEach() throws {
        let (limit, video) = try mixedLimit()
        try scenario.submit(.updateLimit(
            limitID: limit,
            definition: try Fixture.limit("Mixed", lists: [video], sites: ["x.com", "reddit.com", "x.com"], minutes: 30)
        ))
        let stored = try Fixture.limit("Mixed", lists: [video], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(try definition(limit) == stored)
    }

    @Test mutating func aMixedLimitNamingAnUnknownListIsRefused() throws {
        let (limit, video) = try mixedLimit()
        let unknownList = UUID()
        #expect(throws: PolicyError.unknownList(listID: unknownList)) {
            try scenario.submit(.addLimit(
                definition: try Fixture.limit("Other", lists: [video, unknownList], sites: [], minutes: 20)
            ))
        }
        #expect(throws: PolicyError.unknownList(listID: unknownList)) {
            try scenario.submit(.updateLimit(
                limitID: limit,
                definition: try Fixture.limit("Mixed", lists: [unknownList], sites: ["x.com"], minutes: 30)
            ))
        }
        #expect(scenario.snapshot.limits.count == 1)
    }

    @Test mutating func tooManyOwnSitesAreRefused() throws {
        let sites = (0...PolicyLimits.maximumRulesPerChange).map { "site-\($0).example.org" }
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(.addLimit(definition: try Fixture.limit("Many", lists: [], sites: sites, minutes: 20)))
        }
        try scenario.submit(
            .addLimit(definition: try Fixture.limit("Many", lists: [], sites: Array(sites.dropLast()), minutes: 20))
        )
        #expect(scenario.snapshot.limits.count == 1)
    }

    @Test mutating func nothingChosenIsRefused() throws {
        #expect(throws: PolicyError.noListsSelected) {
            try scenario.submit(.addLimit(definition: try Fixture.limit("Empty", lists: [], sites: [], minutes: 20)))
        }
        let (limit, _) = try mixedLimit()
        #expect(throws: PolicyError.noListsSelected) {
            try scenario.submit(
                .updateLimit(limitID: limit, definition: try Fixture.limit("Mixed", lists: [], sites: [], minutes: 30))
            )
        }
    }

    @Test mutating func aQueuedMixedEditWhoseListWasDeletedIsDropped() throws {
        let (limit, video) = try mixedLimit()
        let later = try scenario.addList("Later")
        try scenario.submit(.updateLimit(
            limitID: limit, definition: try Fixture.limit("Mixed", lists: [later], sites: ["x.com"], minutes: 30)
        ))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        try scenario.submit(.deleteList(listID: later))

        #expect(scenario.pass(24 * hour).contains(.changeDropped(pendingChangeID: pending.id)))
        #expect(
            try definition(limit) == (try Fixture.limit("Mixed", lists: [video], sites: ["x.com"], minutes: 30)),
            "the limit keeps covering what it covered"
        )
    }

    @Test mutating func deletingAListStripsItFromAMixedLimit() throws {
        let (limit, video) = try mixedLimit()
        scenario.use([limit], for: 30)
        try scenario.submit(.deleteList(listID: video))
        #expect(try definition(limit).subject.listIDs == [video], "a list with sites waits")

        scenario.pass(24 * hour)
        #expect(try definition(limit) == (try Fixture.limit("Mixed", lists: [], sites: ["x.com"], minutes: 30)))
    }

    @Test mutating func deletesAMixedLimitLeftWithNothing() throws {
        scenario.pass(until: .monday, 12)
        let later = try scenario.addList("Later")
        let keeps = try scenario.addLimit("Keeps", lists: [later], sites: ["x.com"], minutes: 20)
        _ = try scenario.addLimit("Goes", lists: [later], sites: [], minutes: 20)
        #expect(try scenario.submit(.deleteList(listID: later)) == [.changeApplied(change: .deleteList(listID: later))])
        #expect(scenario.snapshot.limits.map(\.id) == [keeps])
    }

    // MARK: - What is refused

    @Test mutating func anIncompleteLimitIsRefused() throws {
        func add(_ definition: LimitDefinition) throws(PolicyError) {
            try scenario.submit(.addLimit(definition: definition))
        }
        #expect(throws: PolicyError.invalidName) { try add(try youtube(30, name: "   ")) }
        #expect(throws: PolicyError.invalidName) {
            try add(try youtube(30, name: String(repeating: "a", count: PolicyLimits.maximumNameBytes + 1)))
        }
        #expect(throws: PolicyError.invalidLimit) { try add(try youtube(0)) }
        #expect(throws: PolicyError.invalidLimit) { try add(try youtube(-30)) }
        #expect(throws: PolicyError.invalidLimit) { try add(try youtube(1_441)) }
        let unknownList = UUID()
        #expect(throws: PolicyError.unknownList(listID: unknownList)) {
            try add(Fixture.limit("News", list: unknownList, minutes: 20))
        }
        #expect(scenario.snapshot.limits.isEmpty)

        try add(try youtube(1))
        try add(try youtube(1_440))
    }

    @Test mutating func anEditIsCheckedLikeANewLimit() throws {
        let limit = try youtubeLimit()
        func update(_ definition: LimitDefinition) throws(PolicyError) {
            try scenario.submit(.updateLimit(limitID: limit, definition: definition))
        }
        #expect(throws: PolicyError.invalidName) { try update(try youtube(30, name: "")) }
        #expect(throws: PolicyError.invalidLimit) { try update(try youtube(0)) }
        let unknownList = UUID()
        #expect(throws: PolicyError.unknownList(listID: unknownList)) {
            try update(Fixture.limit("News", list: unknownList, minutes: 20))
        }
        #expect(throws: PolicyError.nothingToChange) { try update(try youtube(30)) }
        #expect(try definition(limit) == (try youtube(30)))
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func anUnknownLimitIsRefused() throws {
        _ = try youtubeLimit()
        let unknown = UUID()
        #expect(throws: PolicyError.unknownLimit(limitID: unknown)) {
            try scenario.submit(.deleteLimit(limitID: unknown))
        }
        #expect(throws: PolicyError.unknownLimit(limitID: unknown)) {
            try scenario.submit(.updateLimit(limitID: unknown, definition: try youtube(10)))
        }
    }

    @Test mutating func thereIsALimitToTheNumberOfLimits() throws {
        for number in 1...PolicyLimits.maximumLimits {
            _ = try scenario.addLimit("Limit \(number)", site: "site-\(number).example.org", minutes: 30)
        }
        #expect(throws: PolicyError.limitReached) {
            _ = try scenario.addLimit("One too many", site: "example.org", minutes: 30)
        }
        #expect(scenario.snapshot.limits.count == PolicyLimits.maximumLimits)
    }

    // MARK: - The picture for the app

    @Test mutating func theSnapshotListsTheLimitsInTheUsersOrderWithTodaysUsage() throws {
        let youtube = try youtubeLimit()
        let x = try scenario.addLimit("X", site: "x.com", minutes: 1)
        scenario.use([youtube], for: 12)
        scenario.use([x], for: 60)

        let snapshot = scenario.snapshot
        #expect(snapshot.isUsageMeasured)
        #expect(snapshot.limits == [
            LimitStatus(
                limit: DailyLimit(id: youtube, definition: try self.youtube(30)), usedSeconds: 12, isUsedUp: false
            ),
            LimitStatus(
                limit: DailyLimit(id: x, definition: try Fixture.limit("X", site: "x.com", minutes: 1)),
                usedSeconds: 60, isUsedUp: true
            ),
        ])
    }

    // MARK: - Opens a day

    /// Five opens of 20 minutes on x.com with a 30-minute gap, on a Monday noon.
    private mutating func xOpensLimit() throws -> UUID {
        scenario.pass(until: .monday, 12)
        let limit = try scenario.addOpensLimit("X", site: "x.com")
        scenario.reportUsage()
        return limit
    }

    private func xOpens(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> LimitDefinition {
        try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
    }

    @Test mutating func anOpensLimitBlocksItsSitesFromTheStart() throws {
        let limit = try xOpensLimit()
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.opensLimit(limitID: limit)])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        let status = try #require(scenario.snapshot.limits.first)
        #expect(status.opens == OpensStatus(used: 0, openEndTime: nil, nextOpenTime: nil))
        #expect(!status.isUsedUp)
        #expect(status.blockReason(isUsageMeasured: scenario.snapshot.isUsageMeasured) == .opensLimit(limitID: limit))
    }

    @Test mutating func aLimitOfTimeHasNoOpensStatus() throws {
        _ = try youtubeLimit()
        #expect(scenario.snapshot.limits.first?.opens == nil)
    }

    @Test(arguments: [(6, 20, 30), (5, 21, 30), (5, 20, 15), (5, 20, 0)] as [(Int, Int, Int)])
    mutating func moreOrLongerOpensOrAShorterGapWait(count: Int, each: Int, gap: Int) throws {
        let limit = try xOpensLimit()
        let raised = try xOpens(count: count, each: each, gap: gap)
        let events = try scenario.submit(.updateLimit(limitID: limit, definition: raised))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(try definition(limit) == (try xOpens()))
    }

    @Test(arguments: [(4, 20, 30), (5, 10, 30), (5, 20, 60), (1, 1, 24 * 60)] as [(Int, Int, Int)])
    mutating func fewerOrShorterOpensOrALongerGapApplyAtOnce(count: Int, each: Int, gap: Int) throws {
        let limit = try xOpensLimit()
        let lowered = try xOpens(count: count, each: each, gap: gap)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: lowered)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: lowered)),
        ])
        #expect(try definition(limit) == lowered)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }

    @Test mutating func switchingFromTimeToOpensWaits() throws {
        let limit = try youtubeLimit()
        let opens = try Fixture.opensLimit("YouTube", site: "youtube.com")
        let events = try scenario.submit(.updateLimit(limitID: limit, definition: opens))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(try definition(limit).allowance == .timePerDay)
        scenario.pass(24 * hour)
        #expect(try definition(limit) == opens)
        #expect(scenario.activeBlocks.sources.map(\.reason) == [.opensLimit(limitID: limit)])
    }

    @Test mutating func switchingFromOpensToTimeWaits() throws {
        let limit = try xOpensLimit()
        let time = try Fixture.limit("X", site: "x.com", minutes: 5)
        let events = try scenario.submit(.updateLimit(limitID: limit, definition: time))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(events == [.changeQueued(pendingChangeID: pending.id)])
        #expect(try definition(limit) == (try xOpens()))
    }

    @Test mutating func opensOutOfRangeAreRefused() throws {
        let limit = try xOpensLimit()
        let bad = [
            try xOpens(count: 0), try xOpens(count: 51), try xOpens(each: 0), try xOpens(each: 241),
            try xOpens(gap: -1), try xOpens(gap: 24 * 60 + 1),
        ]
        for definition in bad {
            #expect(throws: PolicyError.invalidLimit) { try scenario.submit(.addLimit(definition: definition)) }
            #expect(throws: PolicyError.invalidLimit) {
                try scenario.submit(.updateLimit(limitID: limit, definition: definition))
            }
        }
        #expect(scenario.snapshot.limits.count == 1)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
    }
}
