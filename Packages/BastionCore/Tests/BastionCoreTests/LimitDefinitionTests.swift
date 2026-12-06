import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct LimitDefinitionTests {
    private func youtube(_ minutes: Int, name: String = "YouTube") throws -> LimitDefinition {
        try Fixture.youtubeLimit(minutes: minutes, name: name)
    }

    // MARK: - What is wrong with it

    @Test func aCompleteDefinitionHasNoProblem() throws {
        #expect(try youtube(30).problem == nil)
        #expect(LimitDefinition(name: "News", subject: .list(listID: UUID()), minutesPerDay: 20).problem == nil)
    }

    @Test func aNameIsNeeded() throws {
        #expect(try youtube(30, name: "").problem == .missingName)
        #expect(try youtube(30, name: " \n ").problem == .missingName)
    }

    @Test func theNameIsMeasuredInBytesAfterTrimming() throws {
        let longest = String(repeating: "a", count: PolicyLimits.maximumNameBytes)
        #expect(try youtube(30, name: "  \(longest)  ").problem == nil)
        #expect(try youtube(30, name: longest + "a").problem == .nameTooLong)
    }

    @Test(arguments: [0, -5, 1_441, Int.max])
    func minutesOutsideTheLimitsAreAProblem(minutes: Int) throws {
        #expect(try youtube(minutes).problem == .minutesOutOfRange)
    }

    @Test(arguments: [1, 30, 1_440])
    func minutesInsideTheLimitsAreFine(minutes: Int) throws {
        #expect(try youtube(minutes).problem == nil)
    }

    @Test func theNameIsCheckedBeforeTheMinutes() throws {
        #expect(try youtube(0, name: "").problem == .missingName)
    }

    @Test func problemsAreFoundInAFixedOrder() throws {
        let tooMany = try (0...PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("site\($0).example.org") }
        #expect(tooMany.count == 101)
        func mixed(_ name: String, lists: Set<UUID>, rules: [DomainRule], minutes: Int) -> LimitDefinition {
            LimitDefinition(name: name, subject: .listsAndSites(listIDs: lists, rules: rules), minutesPerDay: minutes)
        }
        let longName = String(repeating: "a", count: PolicyLimits.maximumNameBytes + 1)
        #expect(mixed("", lists: [], rules: tooMany, minutes: 0).problem == .missingName)
        #expect(mixed(longName, lists: [], rules: [], minutes: 0).problem == .nameTooLong)
        #expect(mixed("Mixed", lists: [], rules: [], minutes: 0).problem == .nothingChosen)
        #expect(mixed("Mixed", lists: [UUID()], rules: tooMany, minutes: 0).problem == .tooManySites)
        #expect(mixed("Mixed", lists: [UUID()], rules: [], minutes: 0).problem == .minutesOutOfRange)
        func opens(minutes: Int, count: Int, each: Int, gap: Int) throws -> LimitProblem? {
            var definition = try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
            definition.minutesPerDay = minutes
            return definition.problem
        }
        #expect(try opens(minutes: 0, count: 0, each: 0, gap: -1) == .minutesOutOfRange)
        #expect(try opens(minutes: 30, count: 0, each: 0, gap: -1) == .opensOutOfRange)
        #expect(try opens(minutes: 30, count: 5, each: 0, gap: -1) == .openMinutesOutOfRange)
        #expect(try opens(minutes: 30, count: 5, each: 20, gap: -1) == .gapOutOfRange)
        #expect(try opens(minutes: 30, count: 5, each: 20, gap: 0) == nil)
        #expect(mixed("Mixed", lists: [], rules: [try Fixture.rule("x.com")], minutes: 30).problem == nil)
        #expect(mixed("Mixed", lists: [], rules: Array(tooMany.dropLast()), minutes: 30).problem == nil)
    }

    @Test func theRangesOfOpensAreTheDaemons() throws {
        func problem(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> LimitProblem? {
            try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap).problem
        }
        #expect(try problem(count: 1) == nil)
        #expect(try problem(count: 50) == nil)
        #expect(try problem(count: 51) == .opensOutOfRange)
        #expect(try problem(each: 1) == nil)
        #expect(try problem(each: 240) == nil)
        #expect(try problem(each: 241) == .openMinutesOutOfRange)
        #expect(try problem(gap: 0) == nil)
        #expect(try problem(gap: 24 * 60) == nil)
        #expect(try problem(gap: 24 * 60 + 1) == .gapOutOfRange)
    }

    @Test func aLimitSavedBeforeOpensIsTimeADay() throws {
        let saved = #"{"minutesPerDay":30,"name":"YouTube","subject":{"site":{"rule":{"domain":"youtube.com","scope":"includingSubdomains"}}}}"#
        let decoded = try BastionJSON.makeDecoder().decode(LimitDefinition.self, from: Data(saved.utf8))
        #expect(decoded == (try youtube(30)))
        #expect(decoded.allowance == .timePerDay)
    }

    @Test func theBudgetInSeconds() throws {
        #expect(try youtube(30).secondsPerDay == 1_800)
    }

    // MARK: - What blocks less

    @Test func moreMinutesBlockLess() throws {
        #expect(try youtube(45).blocksLess(than: try youtube(30)))
    }

    @Test func fewerOrTheSameMinutesDoNot() throws {
        #expect(try !youtube(15).blocksLess(than: try youtube(30)))
        #expect(try !youtube(30).blocksLess(than: try youtube(30)))
    }

    @Test func aNewNameAloneDoesNot() throws {
        #expect(try !youtube(30, name: "Video").blocksLess(than: try youtube(30)))
    }

    @Test func addingASiteOrAListDoesNot() throws {
        let video = UUID()
        let old = try Fixture.limit("Mixed", lists: [video], sites: ["x.com"], minutes: 30)
        let moreSites = try Fixture.limit("Mixed", lists: [video], sites: ["x.com", "reddit.com"], minutes: 30)
        let moreLists = try Fixture.limit("Mixed", lists: [video, UUID()], sites: ["x.com"], minutes: 30)
        #expect(moreSites.loosening(from: old) == nil)
        #expect(moreLists.loosening(from: old) == nil)
        #expect(!moreSites.blocksLess(than: old))
        #expect(!moreLists.blocksLess(than: old))
    }

    @Test func removingASiteOrAListDoes() throws {
        let video = UUID()
        let old = try Fixture.limit("Mixed", lists: [video], sites: ["x.com", "reddit.com"], minutes: 30)
        let fewerSites = try Fixture.limit("Mixed", lists: [video], sites: ["x.com"], minutes: 30)
        let fewerLists = try Fixture.limit("Mixed", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(fewerSites.loosening(from: old) == .dropsSites)
        #expect(fewerLists.loosening(from: old) == .dropsSites)
        #expect(fewerSites.blocksLess(than: old))
    }

    @Test func anotherSiteOrANarrowerOneDoes() throws {
        let old = try youtube(30)
        let otherSite = try Fixture.limit("YouTube", site: "x.com", minutes: 30)
        let narrower = LimitDefinition(
            name: "YouTube", subject: .site(rule: try Fixture.rule("youtube.com", .domainOnly)), minutesPerDay: 30
        )
        #expect(otherSite.loosening(from: old) == .dropsSites)
        #expect(narrower.loosening(from: old) == .dropsSites)
    }

    @Test func swappingASiteForAListThatContainsItDoes() throws {
        let old = try youtube(30)
        let aList = Fixture.limit("YouTube", list: UUID(), minutes: 5)
        #expect(aList.loosening(from: old) == .dropsSites, "decided by names: fewer minutes do not make up for it")
    }

    @Test func droppingASiteComesBeforeRaisingTheMinutes() throws {
        let old = try Fixture.limit("Mixed", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)
        let raised = try Fixture.limit("Mixed", lists: [], sites: ["x.com", "reddit.com", "example.org"], minutes: 45)
        let both = try Fixture.limit("Mixed", lists: [], sites: ["x.com"], minutes: 45)
        #expect(raised.loosening(from: old) == .raisesMinutes)
        #expect(both.loosening(from: old) == .dropsSites)
    }

    @Test func moreMinutesAreARaise() throws {
        #expect(try youtube(45).loosening(from: try youtube(30)) == .raisesMinutes)
        #expect(try youtube(15).loosening(from: try youtube(30)) == nil)
    }

    @Test func moreOrLongerOpensOrAShorterGapAreARaiseOfOpens() throws {
        let old = try Fixture.opensLimit("X", site: "x.com", count: 5, minutesEach: 20, gapMinutes: 30)
        func edit(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> LimitLoosening? {
            try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
                .loosening(from: old)
        }
        #expect(try edit(count: 6) == .raisesOpens)
        #expect(try edit(each: 21) == .raisesOpens)
        #expect(try edit(gap: 15) == .raisesOpens)
        #expect(try edit(count: 4, each: 30) == .raisesOpens, "one longer open is enough")
    }

    @Test func fewerOrShorterOpensOrALongerGapDoNot() throws {
        let old = try Fixture.opensLimit("X", site: "x.com", count: 5, minutesEach: 20, gapMinutes: 30)
        func edit(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> LimitLoosening? {
            try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
                .loosening(from: old)
        }
        #expect(try edit(count: 4) == nil)
        #expect(try edit(each: 10) == nil)
        #expect(try edit(gap: 60) == nil)
        #expect(try edit() == nil)
        var otherMinutes = old
        otherMinutes.minutesPerDay = 90
        #expect(otherMinutes.loosening(from: old) == nil, "the minutes of an opens limit are never counted")
    }

    @Test func switchingBetweenTimeAndOpensWaitsBothWays() throws {
        let time = try Fixture.limit("X", site: "x.com", minutes: 30)
        let opens = try Fixture.opensLimit("X", site: "x.com")
        #expect(opens.loosening(from: time) == .changesKind)
        #expect(time.loosening(from: opens) == .changesKind)
        var fewerMinutes = time
        fewerMinutes.minutesPerDay = 5
        #expect(opens.loosening(from: fewerMinutes) == .changesKind)
    }

    @Test func aDroppedSiteWinsOverOpens() throws {
        let old = try Fixture.opensLimit("Mixed", site: "x.com")
        var other = try Fixture.opensLimit("Mixed", site: "reddit.com", count: 10)
        #expect(other.loosening(from: old) == .dropsSites)
        other.allowance = .timePerDay
        #expect(other.loosening(from: old) == .dropsSites)
    }

    // MARK: - What a subject covers

    @Test func aSiteSubjectIsItsOwnRule() throws {
        let rule = try Fixture.rule("youtube.com")
        #expect(LimitSubject.site(rule: rule).rules(in: []) == [rule])
    }

    @Test func aListSubjectFollowsTheListAsItIsNow() throws {
        let news = BlockList(
            id: UUID(), name: "News", rules: [try Fixture.rule("reddit.com"), try Fixture.rule("example.org")]
        )
        let other = BlockList(id: UUID(), name: "Video", rules: [try Fixture.rule("youtube.com")])
        #expect(LimitSubject.list(listID: news.id).rules(in: [other, news]) == news.rules)
        #expect(LimitSubject.list(listID: news.id).rules(in: [other]).isEmpty, "the list is gone")
    }

    @Test func aMixedSubjectStandsForItsListsThenItsOwnSites() throws {
        let news = BlockList(
            id: UUID(), name: "News", rules: [try Fixture.rule("reddit.com"), try Fixture.rule("example.org")]
        )
        let video = BlockList(id: UUID(), name: "Video", rules: [try Fixture.rule("youtube.com")])
        let other = BlockList(id: UUID(), name: "Other", rules: [try Fixture.rule("x.com")])
        let subject = LimitSubject.listsAndSites(
            listIDs: [news.id, video.id], rules: [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        )
        let expected = try ["youtube.com", "reddit.com", "example.org", "x.com"].map { try Fixture.rule($0) }
        #expect(
            subject.rules(in: [video, other, news]) == expected, "lists in the user's order, then own sites, once"
        )
    }

    @Test func aMissingListGivesNoSites() throws {
        let video = BlockList(id: UUID(), name: "Video", rules: [try Fixture.rule("youtube.com")])
        let subject = LimitSubject.listsAndSites(listIDs: [video.id, UUID()], rules: [try Fixture.rule("x.com")])
        #expect(subject.rules(in: [video]) == [try Fixture.rule("youtube.com"), try Fixture.rule("x.com")])
        #expect(subject.rules(in: []) == [try Fixture.rule("x.com")])
    }

    @Test func aSubjectNamesItsListsAndItsOwnSites() throws {
        let listID = UUID()
        let rule = try Fixture.rule("x.com")
        #expect(LimitSubject.site(rule: rule).listIDs.isEmpty)
        #expect(LimitSubject.site(rule: rule).ownRules == [rule])
        #expect(LimitSubject.list(listID: listID).listIDs == [listID])
        #expect(LimitSubject.list(listID: listID).ownRules.isEmpty)
        #expect(LimitSubject.listsAndSites(listIDs: [listID], rules: [rule]).listIDs == [listID])
        #expect(LimitSubject.listsAndSites(listIDs: [listID], rules: [rule]).ownRules == [rule])
        #expect(LimitSubject.listsAndSites(listIDs: [], rules: []).choosesNothing)
        #expect(!LimitSubject.list(listID: listID).choosesNothing)
    }

    @Test func aSoleSiteOrASoleListIsTheSameInEveryForm() throws {
        let listID = UUID()
        let rule = try Fixture.rule("x.com")
        #expect(LimitSubject.site(rule: rule).soleRule == rule)
        #expect(LimitSubject.listsAndSites(listIDs: [], rules: [rule]).soleRule == rule)
        #expect(LimitSubject.listsAndSites(listIDs: [listID], rules: [rule]).soleRule == nil)
        #expect(LimitSubject.listsAndSites(listIDs: [], rules: [rule, try Fixture.rule("reddit.com")]).soleRule == nil)
        #expect(LimitSubject.list(listID: listID).soleListID == listID)
        #expect(LimitSubject.listsAndSites(listIDs: [listID], rules: []).soleListID == listID)
        #expect(LimitSubject.listsAndSites(listIDs: [listID], rules: [rule]).soleListID == nil)
        #expect(LimitSubject.listsAndSites(listIDs: [listID, UUID()], rules: []).soleListID == nil)
        #expect(LimitSubject.site(rule: rule).soleListID == nil)
        #expect(LimitSubject.list(listID: listID).soleRule == nil)
    }

    @Test func coversSupersetsNotSubsets() throws {
        let video = UUID()
        let news = UUID()
        let small = LimitSubject.listsAndSites(listIDs: [video], rules: [try Fixture.rule("x.com")])
        let large = LimitSubject.listsAndSites(
            listIDs: [video, news], rules: [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        )
        #expect(large.covers(small))
        #expect(!small.covers(large))
        #expect(small.covers(small))
        let otherScope = LimitSubject.listsAndSites(listIDs: [video], rules: [try Fixture.rule("x.com", .domainOnly)])
        #expect(!otherScope.covers(small), "a rule compares with its scope")
    }

    @Test func aSiteOrAListCoversItsMixedForm() throws {
        let listID = UUID()
        let rule = try Fixture.rule("x.com")
        let site = LimitSubject.site(rule: rule)
        let siteMixed = LimitSubject.listsAndSites(listIDs: [], rules: [rule])
        let list = LimitSubject.list(listID: listID)
        let listMixed = LimitSubject.listsAndSites(listIDs: [listID], rules: [])
        #expect(site.covers(siteMixed) && siteMixed.covers(site))
        #expect(list.covers(listMixed) && listMixed.covers(list))
        #expect(!list.covers(site) && !site.covers(list))
    }

    @Test func aLimitBlocksNothingOnlyWhenItCoversNoSite() throws {
        let news = BlockList(id: UUID(), name: "News", rules: [try Fixture.rule("reddit.com")])
        let empty = BlockList(id: UUID(), name: "Later", rules: [])
        #expect(!(try youtube(30).blocksNothing(in: [])))
        #expect(!Fixture.limit("News", list: news.id, minutes: 20).blocksNothing(in: [news, empty]))
        #expect(Fixture.limit("Later", list: empty.id, minutes: 20).blocksNothing(in: [news, empty]))
        #expect(Fixture.limit("News", list: news.id, minutes: 20).blocksNothing(in: [empty]), "the list is gone")
    }
}
