import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// The line each queued change gets in the pending-changes list.
@Suite struct ChangeSummaryTests {
    private let social = BlockList(id: UUID(), name: "Social")
    private let workHours = Schedule(
        id: UUID(),
        definition: Fixture.schedule("Work hours", lists: [], on: Weekday.workdays, from: 9, to: 18)
    )

    private func summary(_ change: Change, limits: [DailyLimit] = []) throws -> String {
        change.summary(lists: [social], schedules: [workHours], limits: limits, in: try FixedContext.british())
    }

    @Test func lists() throws {
        #expect(try summary(.addList(name: "News")) == "Add the list “News”")
        #expect(try summary(.renameList(listID: social.id, name: "Feeds")) == "Rename a list to “Feeds”")
        #expect(try summary(.deleteList(listID: social.id)) == "Delete the list Social")
        #expect(try summary(.deleteList(listID: UUID())) == "Delete the list a deleted list")
    }

    @Test func sites() throws {
        let rule = try Fixture.rule("x.com")
        #expect(try summary(.addRule(rule: rule, to: .alwaysOnList)) == "Add x.com to the Always-on list")
        #expect(try summary(.removeRule(rule: rule, from: .list(listID: social.id))) == "Remove x.com from Social")
        #expect(try summary(.removeRule(rule: rule, from: .list(listID: UUID()))) == "Remove x.com from a deleted list")
    }

    @Test func severalSitesAtOnce() throws {
        let rules = [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        #expect(try summary(.addListWithRules(name: "News", rules: rules)) == "Add the list “News”")
        #expect(try summary(.addRules(rules: rules, to: .list(listID: social.id))) == "Add 2 sites to Social")
        #expect(try summary(.addRules(rules: [rules[0]], to: .alwaysOnList)) == "Add x.com to the Always-on list")
    }

    @Test func thePresetAndTheCooldowns() throws {
        #expect(try summary(.setAdultPreset(enabled: true)) == "Switch Adult content on")
        #expect(try summary(.setAdultPreset(enabled: false)) == "Switch Adult content off")
        #expect(try summary(.setEndEarlyWait(seconds: 0)) == "Change the end-early wait to No wait")
        #expect(try summary(.setEndEarlyWait(seconds: 600)) == "Change the end-early wait to 10 min")
        #expect(try summary(.setLooseningCooldown(seconds: 43_200)) == "Change the cooldown to 12 hours")
    }

    @Test func schedules() throws {
        let evenings = Fixture.schedule("Evenings", lists: [], on: [.saturday, .sunday], from: 19, to: 22)
        #expect(try summary(.addSchedule(definition: evenings)) == "Add the schedule “Evenings”")
        #expect(try summary(.updateSchedule(scheduleID: workHours.id, definition: evenings))
            == "Shorten Work hours to Sat and Sun · 19:00–22:00")
        #expect(try summary(.deleteSchedule(scheduleID: workHours.id)) == "Delete the schedule Work hours")
        #expect(try summary(.deleteSchedule(scheduleID: UUID())) == "Delete the schedule a deleted schedule")
    }

    @Test func aQueuedEditThatDropsASiteChangesWhatTheScheduleBlocks() throws {
        let withSite = Schedule(
            id: UUID(),
            definition: Fixture.schedule(
                "Work hours", lists: [social.id], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
                from: 9, to: 18
            )
        )
        let sameHours = Fixture.schedule("Work hours", lists: [social.id], on: Weekday.workdays, from: 9, to: 18)
        let otherHours = Fixture.schedule("Work hours", lists: [social.id], on: Weekday.workdays, from: 10, to: 16)
        func summary(_ definition: ScheduleDefinition) throws -> String {
            Change.updateSchedule(scheduleID: withSite.id, definition: definition)
                .summary(lists: [social], schedules: [withSite], limits: [], in: try FixedContext.british())
        }
        #expect(try summary(sameHours) == "Change what Work hours blocks")
        #expect(try summary(otherHours) == "Change what Work hours blocks, to Weekdays · 10:00–16:00")
    }

    @Test func aShortenedScheduleIsWordedWithTheContextsClock() throws {
        let evenings = Fixture.schedule("Evenings", lists: [], on: [.saturday], from: 19, to: 22)
        let change = Change.updateSchedule(scheduleID: workHours.id, definition: evenings)
        let text = change.summary(lists: [], schedules: [workHours], limits: [], in: try FixedContext.american())
        let hours = "\(FixedContext.twelveHour("7:00", "PM"))–\(FixedContext.twelveHour("10:00", "PM"))"
        #expect(text == "Shorten Work hours to Sat · \(hours)")
    }

    @Test func limits() throws {
        let youTube = DailyLimit(id: UUID(), definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let raised = try Fixture.limit("YouTube", site: "youtube.com", minutes: 45)
        let moved = try Fixture.limit("YouTube", site: "x.com", minutes: 30)
        let movedAndRaised = try Fixture.limit("YouTube", site: "x.com", minutes: 60)
        #expect(try summary(.addLimit(definition: raised)) == "Add the limit “YouTube”")
        #expect(try summary(.updateLimit(limitID: youTube.id, definition: raised), limits: [youTube])
            == "Raise the YouTube limit from 30 to 45 min")
        #expect(try summary(.updateLimit(limitID: youTube.id, definition: moved), limits: [youTube])
            == "Change what the YouTube limit covers")
        #expect(try summary(.updateLimit(limitID: youTube.id, definition: movedAndRaised), limits: [youTube])
            == "Change what the YouTube limit covers, with 60 min a day")
        #expect(try summary(.updateLimit(limitID: UUID(), definition: raised), limits: [youTube])
            == "Change a deleted limit to 45 min a day")
        #expect(try summary(.deleteLimit(limitID: youTube.id), limits: [youTube]) == "Delete the YouTube limit")
        #expect(try summary(.deleteLimit(limitID: UUID()), limits: [youTube]) == "Delete a deleted limit")
    }

    @Test func aLimitEditIsWordedByWhyItBlocksLess() throws {
        let youTube = DailyLimit(id: UUID(), definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let mixedRaise = try Fixture.limit("YouTube", lists: [], sites: ["youtube.com"], minutes: 45)
        #expect(try summary(.updateLimit(limitID: youTube.id, definition: mixedRaise), limits: [youTube])
            == "Raise the YouTube limit from 30 to 45 min", "its mixed form names the same site")
        let mixed = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com"], minutes: 30)
        )
        let dropped = try Fixture.limit("Mixed", lists: [social.id], sites: [], minutes: 30)
        #expect(try summary(.updateLimit(limitID: mixed.id, definition: dropped), limits: [mixed])
            == "Change what the Mixed limit covers")
        let droppedAndRaised = try Fixture.limit("Mixed", lists: [social.id], sites: [], minutes: 40)
        #expect(try summary(.updateLimit(limitID: mixed.id, definition: droppedAndRaised), limits: [mixed])
            == "Change what the Mixed limit covers, with 40 min a day")
        let widened = try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(try summary(.updateLimit(limitID: mixed.id, definition: widened), limits: [mixed])
            == "Change the Mixed limit")
    }

    @Test func anOpensEditIsWordedByWhyItBlocksLess() throws {
        let time = DailyLimit(id: UUID(), definition: try Fixture.limit("X", site: "x.com", minutes: 30))
        let opens = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        #expect(try summary(.updateLimit(limitID: time.id, definition: opens.definition), limits: [time])
            == "Switch the X limit to opens a day")
        #expect(try summary(.updateLimit(limitID: opens.id, definition: time.definition), limits: [opens])
            == "Switch the X limit to time a day")
        let more = try Fixture.opensLimit("X", site: "x.com", count: 8)
        #expect(try summary(.updateLimit(limitID: opens.id, definition: more), limits: [opens])
            == "Allow more or longer opens on the X limit")
        #expect(try summary(.updateLimit(limitID: UUID(), definition: more), limits: [opens])
            == "Change a deleted limit to 8 opens a day")
        #expect(try summary(.updateLimit(limitID: UUID(), definition: try Fixture.opensLimit("X", site: "x.com", count: 1)))
            == "Change a deleted limit to 1 open a day")
    }
}
