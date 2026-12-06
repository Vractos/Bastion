import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// A schedule's days, hours and what it is doing, in words.
@Suite struct ScheduleTextTests {
    private let social = BlockList(id: UUID(), name: "Social")
    private let video = BlockList(id: UUID(), name: "Video")

    private func workHours(on weekdays: Set<Weekday> = Weekday.workdays) -> ScheduleDefinition {
        Fixture.schedule("Work hours", lists: [social.id], on: weekdays, from: 9, to: 18)
    }

    @Test func daysWithAName() throws {
        let context = try FixedContext.british()
        #expect(ScheduleText.days(Set(Weekday.allCases), in: context) == "Every day")
        #expect(ScheduleText.days(Weekday.workdays, in: context) == "Weekdays")
        #expect(ScheduleText.days([], in: context) == "No days")
    }

    @Test func otherDaysAreListedMondayFirst() throws {
        let context = try FixedContext.british()
        #expect(ScheduleText.days([.sunday, .saturday], in: context) == "Sat and Sun")
        #expect(ScheduleText.days([.wednesday], in: context) == "Wed")
    }

    @Test func threeDaysAreJoinedAsTheRegionJoinsThem() throws {
        let days: Set<Weekday> = [.friday, .monday, .wednesday]
        #expect(ScheduleText.days(days, in: try FixedContext.british()) == "Mon, Wed and Fri")
        #expect(ScheduleText.days(days, in: try FixedContext.american()) == "Mon, Wed, and Fri")
    }

    @Test func aWeekdayByItsShortAndFullName() throws {
        let context = try FixedContext.british()
        #expect(ScheduleText.shortName(of: .sunday, in: context) == "Sun")
        #expect(ScheduleText.fullName(of: .sunday, in: context) == "Sunday")
        #expect(ScheduleText.fullName(of: .saturday, in: context) == "Saturday")
    }

    @Test func aTimeOfDayFollowsTheClockOfTheContext() throws {
        #expect(ScheduleText.time(atMinute: 18 * 60, in: try FixedContext.british()) == "18:00")
        #expect(ScheduleText.time(atMinute: 0, in: try FixedContext.british()) == "0:00")
        let american = try FixedContext.american()
        #expect(ScheduleText.time(atMinute: 18 * 60, in: american) == FixedContext.twelveHour("6:00", "PM"))
        #expect(ScheduleText.time(atMinute: 0, in: american) == FixedContext.twelveHour("12:00", "AM"))
    }

    @Test func whetherTimesCarryAMOrPM() throws {
        #expect(!ScheduleText.usesTwelveHourClock(in: try FixedContext.british()))
        #expect(ScheduleText.usesTwelveHourClock(in: try FixedContext.american()))
    }

    @Test func aMinuteOfTheDayAndBackInTheContextsTimeZone() throws {
        let context = try FixedContext.british(timeZone: "America/New_York")
        let date = ScheduleText.date(atMinute: 22 * 60 + 15, in: context)
        #expect(ScheduleText.minuteOfDay(of: date, in: context) == 22 * 60 + 15)
        // 10:00 UTC is 05:00 in New York, so "today" is still the 19th there.
        #expect(date == (try Fixture.date("2026-11-20T03:15:00Z")))
    }

    @Test func anHourMissingOnTheDayTheClocksGoForwardStillGetsALabel() throws {
        // London skips from 01:00 to 02:00 on 29 March 2026. Foundation moves a time in the
        // gap to the first minute after it; the times after the gap are not shifted.
        let context = try FixedContext.british(at: "2026-03-29T12:00:00Z", timeZone: "Europe/London")
        #expect(ScheduleText.time(atMinute: 60 + 30, in: context) == "2:00")
        #expect(ScheduleText.time(atMinute: 3 * 60, in: context) == "3:00")
    }

    @Test func hoursAndDays() throws {
        let context = try FixedContext.british()
        #expect(ScheduleText.hours(of: workHours(), in: context) == "9:00–18:00")
        #expect(ScheduleText.daysAndHours(of: workHours(), in: context) == "Weekdays · 9:00–18:00")
        #expect(ScheduleText.activeUntil(of: workHours(), in: context) == "Active until 18:00")
        let american = try FixedContext.american()
        let twelveHour = "\(FixedContext.twelveHour("9:00", "AM"))–\(FixedContext.twelveHour("6:00", "PM"))"
        #expect(ScheduleText.hours(of: workHours(), in: american) == twelveHour)
    }

    @Test func theExplainerOfTheEditor() throws {
        let context = try FixedContext.british()
        #expect(ScheduleText.explainer(of: workHours(on: Set(Weekday.allCases)), in: context)
            == "Blocks these every day from 9:00 to 18:00, on top of what is always blocked.")
        #expect(ScheduleText.explainer(of: workHours(), in: context)
            == "Blocks these on weekdays from 9:00 to 18:00, on top of what is always blocked.")
        #expect(ScheduleText.explainer(of: workHours(on: [.sunday, .saturday]), in: context)
            == "Blocks these on Sat and Sun from 9:00 to 18:00, on top of what is always blocked.")
        #expect(ScheduleText.explainer(of: workHours(on: []), in: context) == "It has no days, so it never blocks.")
        let american = try FixedContext.american()
        #expect(ScheduleText.explainer(of: workHours(), in: american) == "Blocks these on weekdays from "
            + "\(FixedContext.twelveHour("9:00", "AM")) to \(FixedContext.twelveHour("6:00", "PM")), "
            + "on top of what is always blocked.")
    }

    @Test func theListNamesInTheOrderListsAreShown() {
        let definition = Fixture.schedule("Evenings", lists: [video.id, social.id], on: [.monday], from: 19, to: 22)
        #expect(ScheduleText.listNames(of: definition, in: [social, video]) == "Social, Video")
        #expect(ScheduleText.listNames(of: definition, in: []) == "Nothing chosen")
    }

    @Test func theSitesOfItsOwnComeAfterItsLists() throws {
        let rules = [try Fixture.rule("reddit.com"), try Fixture.rule("example.org")]
        let definition = Fixture.schedule("Evenings", lists: [social.id], rules: rules, on: [.monday], from: 19, to: 22)
        let sitesOnly = Fixture.schedule("Evenings", lists: [], rules: rules, on: [.monday], from: 19, to: 22)
        #expect(ScheduleText.listNames(of: definition, in: [social, video]) == "Social, reddit.com, example.org")
        #expect(ScheduleText.listNames(of: sitesOnly, in: [social, video]) == "reddit.com, example.org")
    }

    @Test func whenAClosedScheduleStartsNext() throws {
        let context = try FixedContext.british()
        let thursdayMorning = WeekMoment(weekday: .thursday, minuteOfDay: 8 * 60)
        let thursdayEvening = WeekMoment(weekday: .thursday, minuteOfDay: 20 * 60)
        let fridayEvening = WeekMoment(weekday: .friday, minuteOfDay: 20 * 60)
        #expect(ScheduleText.startsNext(of: workHours(), from: thursdayMorning, in: context) == "Starts today at 9:00")
        #expect(ScheduleText.startsNext(of: workHours(), from: thursdayEvening, in: context)
            == "Starts tomorrow at 9:00")
        #expect(ScheduleText.startsNext(of: workHours(), from: fridayEvening, in: context) == "Starts Monday at 9:00")
        #expect(ScheduleText.startsNext(of: workHours(on: []), from: fridayEvening, in: context) == "Never starts")
    }

    @Test func aScheduleOnOneDayStartsAWeekLaterOnceItHasStarted() throws {
        let context = try FixedContext.british()
        let thursdayNoon = WeekMoment(weekday: .thursday, minuteOfDay: 12 * 60)
        #expect(ScheduleText.startsNext(of: workHours(on: [.thursday]), from: thursdayNoon, in: context)
            == "Starts Thursday at 9:00")
    }

    @Test func theScheduleThatOpensNext() throws {
        let context = try FixedContext.american()
        let time = FixedContext.twelveHour("9:00", "AM")
        let thursdayMorning = WeekMoment(weekday: .thursday, minuteOfDay: 8 * 60)
        let thursdayEvening = WeekMoment(weekday: .thursday, minuteOfDay: 20 * 60)
        let saturday = WeekMoment(weekday: .saturday, minuteOfDay: 12 * 60)
        #expect(ScheduleText.nextUp(workHours(), from: thursdayMorning, in: context)
            == "Next: Work hours, today at \(time).")
        #expect(ScheduleText.nextUp(workHours(), from: thursdayEvening, in: context)
            == "Next: Work hours, tomorrow at \(time).")
        #expect(ScheduleText.nextUp(workHours(), from: saturday, in: context) == "Next: Work hours, Monday at \(time).")
        #expect(ScheduleText.nextUp(workHours(on: []), from: saturday, in: context) == nil)
    }

    @Test func aWaitingChangeSaysWhetherItDeletesOrShortens() throws {
        let context = try FixedContext.british()
        let id = UUID()
        let due = try Fixture.date("2026-11-20T09:00:00Z")
        let current = Fixture.schedule("Work hours", lists: [social.id], on: Weekday.workdays, from: 8, to: 18)
        let deletion = PendingChangeStatus(id: UUID(), change: .deleteSchedule(scheduleID: id), takesEffectAt: due)
        let edit = PendingChangeStatus(
            id: UUID(), change: .updateSchedule(scheduleID: id, definition: workHours()), takesEffectAt: due
        )
        #expect(ScheduleText.pending(deletion, of: current, in: context) == "Deleted in 23 h")
        #expect(ScheduleText.pending(edit, of: current, in: context) == "Shorter in 23 h")
    }

    @Test func aWaitingEditThatDropsASiteChangesWhatItBlocks() throws {
        let context = try FixedContext.british()
        let id = UUID()
        let due = try Fixture.date("2026-11-20T09:00:00Z")
        let current = Fixture.schedule(
            "Work hours", lists: [social.id], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
            from: 9, to: 18
        )
        let edit = PendingChangeStatus(
            id: UUID(), change: .updateSchedule(scheduleID: id, definition: workHours()), takesEffectAt: due
        )
        #expect(ScheduleText.pending(edit, of: current, in: context) == "Changes in 23 h")
    }

    @Test func theHeadlineNamesTheFirstOpenScheduleAndCountsTheRest() throws {
        let context = try FixedContext.british()
        let work = Schedule(id: UUID(), definition: workHours())
        let evening = Schedule(id: UUID(), definition: Fixture.schedule("Evening", lists: [], on: [], from: 19, to: 22))
        #expect(ScheduleText.activeHeadline([], hasSchedules: false, in: context) == "No schedules yet")
        #expect(ScheduleText.activeHeadline([], hasSchedules: true, in: context) == "Nothing active right now")
        #expect(ScheduleText.activeHeadline([work], hasSchedules: true, in: context) == "Work hours, until 18:00")
        #expect(ScheduleText.activeHeadline([work, evening], hasSchedules: true, in: context)
            == "Work hours, until 18:00, and 1 more")
    }

    @Test func whyAScheduleCannotBeSaved() {
        #expect(ScheduleText.reason(for: .missingName) == "Give the schedule a name.")
        #expect(ScheduleText.reason(for: .nameTooLong) == "That name is too long.")
        #expect(ScheduleText.reason(for: .nothingChosen) == "Choose a list or add a site.")
        #expect(ScheduleText.reason(for: .tooManySites) == "A schedule can block at most 100 sites of its own.")
        #expect(ScheduleText.reason(for: .noDays) == "Choose at least one day.")
        #expect(ScheduleText.reason(for: .sameStartAndEnd) == "The start and the end have to differ.")
    }

    @Test func anOpenScheduleNamesWhatItAlreadyBlocks() throws {
        let context = try FixedContext.british()
        let both = Fixture.schedule("Work hours", lists: [social.id, video.id], on: Weekday.workdays, from: 9, to: 18)
        #expect(ScheduleText.alreadyBlocks(both, in: [social, video], context: context)
            == "Already blocks Social and Video.")
        #expect(ScheduleText.alreadyBlocks(both, in: [], context: context)
            == "It has no lists or sites, so it blocks nothing.")
    }

    @Test func anOpenScheduleNamesItsSitesOfItsOwnAfterItsLists() throws {
        let context = try FixedContext.british()
        let rules = [try Fixture.rule("reddit.com"), try Fixture.rule("example.org")]
        let sitesOnly = Fixture.schedule("Work hours", lists: [], rules: rules, on: Weekday.workdays, from: 9, to: 18)
        let both = Fixture.schedule(
            "Work hours", lists: [social.id], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
            from: 9, to: 18
        )
        #expect(ScheduleText.alreadyBlocks(sitesOnly, in: [social], context: context)
            == "Already blocks reddit.com and example.org.")
        #expect(ScheduleText.alreadyBlocks(both, in: [social], context: context)
            == "Already blocks Social and reddit.com.")
    }
}
