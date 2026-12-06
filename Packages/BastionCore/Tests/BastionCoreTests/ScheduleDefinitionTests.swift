import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct ScheduleDefinitionTests {
    private static let social = UUID()
    private static let video = UUID()

    private func schedule(
        _ weekdays: Set<Weekday>, from start: Int, to end: Int, lists: Set<UUID> = [social], rules: [DomainRule] = []
    ) -> ScheduleDefinition {
        Fixture.schedule("Work hours", lists: lists, rules: rules, on: weekdays, from: start, to: end)
    }

    private func at(_ weekday: Weekday, _ hour: Int, _ minute: Int = 0) -> WeekMoment {
        WeekMoment(weekday: weekday, minuteOfDay: hour * 60 + minute)
    }

    // MARK: - When a window is open

    @Test func aDaytimeWindowIsOpenFromItsStartUntilJustBeforeItsEnd() {
        let workHours = schedule(Weekday.workdays, from: 9, to: 18)
        #expect(!workHours.isOpen(at: at(.monday, 8, 59)))
        #expect(workHours.isOpen(at: at(.monday, 9)))
        #expect(workHours.isOpen(at: at(.friday, 17, 59)))
        #expect(!workHours.isOpen(at: at(.friday, 18)))
        #expect(!workHours.isOpen(at: at(.saturday, 12)))
    }

    @Test func aWindowPastMidnightBelongsToTheDayItStartsOn() {
        let fridayNight = schedule([.friday], from: 22, to: 7)
        #expect(fridayNight.runsPastMidnight)
        #expect(fridayNight.lengthInMinutes == 9 * 60)
        #expect(fridayNight.isOpen(at: at(.friday, 23)))
        #expect(fridayNight.isOpen(at: at(.saturday, 6, 59)))
        #expect(!fridayNight.isOpen(at: at(.saturday, 7)))
        #expect(!fridayNight.isOpen(at: at(.friday, 3)), "Friday 03:00 would belong to Thursday night")
        #expect(!fridayNight.isOpen(at: at(.saturday, 23)))
    }

    @Test func withoutDaysOrListsNothingIsBlocked() {
        #expect(schedule([], from: 9, to: 18).blocksNothing)
        #expect(schedule(Weekday.workdays, from: 9, to: 18, lists: []).blocksNothing)
        #expect(!schedule(Weekday.workdays, from: 9, to: 18).blocksNothing)
    }

    @Test func sitesAloneAreSomethingToBlock() throws {
        let sitesOnly = schedule(Weekday.workdays, from: 9, to: 18, lists: [], rules: [try Fixture.rule("reddit.com")])
        #expect(!sitesOnly.blocksNothing)
        #expect(sitesOnly.problem == nil)
    }

    // MARK: - Saved before sites of its own

    @Test func aDefinitionSavedWithoutSitesDecodesWithNone() throws {
        let json = #"{"endMinute":1080,"listIDs":[],"name":"Work hours","startMinute":540,"weekdays":[2]}"#
        let definition = try BastionJSON.makeDecoder().decode(ScheduleDefinition.self, from: Data(json.utf8))
        #expect(definition == Fixture.schedule("Work hours", lists: [], on: [.monday], from: 9, to: 18))
        #expect(definition.rules.isEmpty)
    }

    // MARK: - What counts as blocking at least as much

    @Test func aLongerWindowCoversAShorterOne() {
        let short = schedule(Weekday.workdays, from: 9, to: 17)
        let long = schedule(Weekday.workdays, from: 8, to: 18)
        #expect(long.covers(short))
        #expect(!short.covers(long))
    }

    @Test func aShiftedWindowDoesNotCoverTheOriginal() {
        #expect(!schedule(Weekday.workdays, from: 10, to: 19).covers(schedule(Weekday.workdays, from: 9, to: 18)))
    }

    @Test func moreDaysCoverFewerAndFewerDoNotCoverMore() {
        let weekdaysOnly = schedule(Weekday.workdays, from: 9, to: 18)
        let everyDay = schedule(Set(Weekday.allCases), from: 9, to: 18)
        #expect(everyDay.covers(weekdaysOnly))
        #expect(!weekdaysOnly.covers(everyDay))
    }

    @Test func droppingAListIsNotCovering() {
        let both = schedule(Weekday.workdays, from: 9, to: 18, lists: [Self.social, Self.video])
        let one = schedule(Weekday.workdays, from: 9, to: 18, lists: [Self.social])
        #expect(both.covers(one))
        #expect(!one.covers(both))
    }

    @Test func droppingASiteIsNotCovering() throws {
        let both = schedule(
            Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("reddit.com"), try Fixture.rule("x.com")]
        )
        let one = schedule(Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("x.com")])
        #expect(!one.covers(both))
        #expect(!one.coversEverySite(of: both))
        #expect(one.blocksLess(than: both))
    }

    @Test func addingASiteCovers() throws {
        let current = schedule(Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("x.com")])
        let more = schedule(
            Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("reddit.com"), try Fixture.rule("x.com")]
        )
        #expect(more.covers(current))
        #expect(more.coversEverySite(of: current))
        #expect(!more.blocksLess(than: current))
    }

    @Test func anotherScopeForTheSameSiteIsNotCovering() throws {
        let current = schedule(Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("x.com", .domainOnly)])
        let wider = schedule(Weekday.workdays, from: 9, to: 18, rules: [try Fixture.rule("x.com")])
        #expect(wider.blocksLess(than: current), "conservative on purpose: the scope is part of the site")
    }

    @Test func aNightWindowIsCoveredByTwoDayWindowsOnlyIfTheyMeet() {
        let night = schedule([.friday], from: 22, to: 2)
        #expect(schedule([.friday, .saturday], from: 0, to: 23, lists: [Self.social]).covers(night) == false)
        #expect(schedule([.friday], from: 21, to: 3).covers(night))
    }

    @Test func anythingCoversAScheduleThatBlocksNothing() {
        #expect(schedule([.monday], from: 9, to: 10).covers(schedule([], from: 0, to: 23)))
    }

    @Test func anEditBlocksLessUnlessItCoversWhatWasThere() {
        let current = schedule(Weekday.workdays, from: 9, to: 18)
        #expect(!schedule(Weekday.workdays, from: 8, to: 19).blocksLess(than: current))
        #expect(!current.blocksLess(than: current))
        #expect(schedule(Weekday.workdays, from: 9, to: 17).blocksLess(than: current))
        #expect(
            schedule(Weekday.workdays, from: 10, to: 19).blocksLess(than: current),
            "moved: part of the old hours is gone"
        )
    }

    // MARK: - What makes a definition incomplete

    @Test func problemsAreFoundInAFixedOrder() throws {
        func problem(
            name: String = "Work", lists: Set<UUID> = [Self.social], rules: [DomainRule] = [],
            days: Set<Weekday> = Weekday.workdays, start: Int = 540, end: Int = 1_080
        ) -> ScheduleProblem? {
            ScheduleDefinition(
                name: name, listIDs: lists, rules: rules, weekdays: days, startMinute: start, endMinute: end
            ).problem
        }
        let tooMany = try (0...PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("s\($0).example.org") }
        #expect(problem() == nil)
        #expect(problem(name: "  \n") == .missingName)
        #expect(problem(name: String(repeating: "a", count: PolicyLimits.maximumNameBytes + 1)) == .nameTooLong)
        #expect(problem(lists: []) == .nothingChosen)
        #expect(problem(lists: [], rules: tooMany) == .tooManySites)
        #expect(problem(rules: tooMany, days: []) == .tooManySites, "the sites are checked before the days")
        #expect(problem(days: []) == .noDays)
        #expect(problem(start: -1) == .minuteOutOfRange)
        #expect(problem(end: 1_440) == .minuteOutOfRange)
        #expect(problem(start: 600, end: 600) == .sameStartAndEnd)
        #expect(problem(name: "", lists: [], days: []) == .missingName, "the name is checked first")
    }

    @Test func itsListsComeInTheOrderTheyAreGiven() {
        let lists = [
            BlockList(id: Self.video, name: "Video"), BlockList(id: UUID(), name: "News"),
            BlockList(id: Self.social, name: "Social")
        ]
        let both = schedule(Weekday.workdays, from: 9, to: 18, lists: [Self.social, Self.video])
        #expect(both.lists(in: lists).map(\.name) == ["Video", "Social"])
    }

    // MARK: - For the "until 18:00" and "starts Saturday at 08:00" lines

    @Test func theClosingTimeIsADateInTheGivenTimeZone() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let fridayMorning = try Fixture.date("2026-11-20T10:30:45Z")
        let workHours = schedule(Weekday.workdays, from: 9, to: 18)
        #expect(
            workHours.closingTime(after: fridayMorning, timeZone: utc) == (try Fixture.date("2026-11-20T18:00:00Z"))
        )

        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(workHours.closingTime(after: fridayMorning, timeZone: tokyo) == nil, "19:30 on Friday in Tokyo: closed")
    }

    @Test func theTimeUntilAnOpenWindowCloses() {
        let workHours = schedule(Weekday.workdays, from: 9, to: 18)
        #expect(workHours.minutesUntilClose(from: at(.monday, 17, 30)) == 30)
        #expect(workHours.minutesUntilClose(from: at(.monday, 18)) == nil)

        let night = schedule([.friday], from: 22, to: 7)
        #expect(night.minutesUntilClose(from: at(.friday, 23)) == 8 * 60)
        #expect(night.minutesUntilClose(from: at(.saturday, 6)) == 60)
    }

    @Test func theTimeUntilTheNextWindowOpens() {
        let workHours = schedule(Weekday.workdays, from: 9, to: 18)
        #expect(workHours.minutesUntilNextOpening(from: at(.monday, 8)) == 60)
        #expect(
            workHours.minutesUntilNextOpening(from: at(.monday, 9)) == 24 * 60,
            "while open, the next opening is tomorrow's"
        )
        #expect(workHours.minutesUntilNextOpening(from: at(.friday, 18)) == (2 * 24 + 15) * 60)
        #expect(
            schedule([.monday], from: 9, to: 18).minutesUntilNextOpening(from: at(.monday, 10)) == (7 * 24 - 1) * 60
        )
        #expect(schedule([], from: 9, to: 18).minutesUntilNextOpening(from: at(.monday, 8)) == nil)
    }

    @Test func theNextToOpenLeavesOutTheOpenOnesAndThoseWithoutDays() {
        let early = Schedule(id: UUID(), definition: schedule(Weekday.workdays, from: 8, to: 9))
        let late = Schedule(id: UUID(), definition: schedule(Weekday.workdays, from: 20, to: 22))
        let never = Schedule(id: UUID(), definition: schedule([], from: 9, to: 18))
        let all = [never, late, early]
        let mondayMorning = at(.monday, 7)
        #expect(Schedule.nextToOpen(among: all, excludingActive: [], from: mondayMorning) == early)
        #expect(Schedule.nextToOpen(among: all, excludingActive: [early.id], from: mondayMorning) == late)
        #expect(Schedule.nextToOpen(among: all, excludingActive: [early.id, late.id], from: mondayMorning) == nil)
    }
}
