import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// What a change did once it took effect, named as things were called before it.
@Suite struct ChangeAppliedSummaryTests {
    private let social = BlockList(id: UUID(), name: "Social")
    private let workHours = Schedule(
        id: UUID(),
        definition: Fixture.schedule("Work hours", lists: [], on: Weekday.workdays, from: 9, to: 18)
    )

    /// The baseline from before `change` applied, with it still waiting.
    private func applied(_ change: Change, limits: [DailyLimit] = []) throws -> String {
        let waiting = PendingChangeStatus(
            id: UUID(), change: change, takesEffectAt: try Fixture.date("2026-11-19T10:01:00Z")
        )
        let before = StatusPicture(
            lists: [social], pendingChanges: [waiting], schedules: [workHours],
            limits: limits.map { StatusPicture.limit($0, used: 0) }
        )
        return change.appliedSummary(before: before.baseline, in: try FixedContext.british())
    }

    @Test func lists() throws {
        #expect(try applied(.addList(name: "News")) == "The list “News” was added")
        #expect(try applied(.renameList(listID: social.id, name: "Feeds")) == "Social was renamed to “Feeds”")
        #expect(try applied(.renameList(listID: UUID(), name: "Feeds")) == "A list was renamed to “Feeds”")
        #expect(try applied(.deleteList(listID: social.id)) == "The list Social was deleted")
        #expect(try applied(.deleteList(listID: UUID())) == "A list was deleted")
    }

    @Test func sites() throws {
        let rule = try Fixture.rule("x.com")
        #expect(try applied(.removeRule(rule: rule, from: .list(listID: social.id))) == "x.com was removed from Social")
        #expect(try applied(.removeRule(rule: rule, from: .alwaysOnList))
            == "x.com was removed from the Always-on list")
        #expect(try applied(.addRule(rule: rule, to: .list(listID: UUID()))) == "x.com was added to a deleted list")
    }

    @Test func severalSitesAtOnce() throws {
        let rules = [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        #expect(try applied(.addListWithRules(name: "News", rules: rules)) == "The list “News” was added")
        #expect(try applied(.addRules(rules: rules, to: .list(listID: social.id))) == "2 sites were added to Social")
        #expect(try applied(.addRules(rules: [rules[0]], to: .alwaysOnList)) == "x.com was added to the Always-on list")
    }

    @Test func thePresetAndTheCooldowns() throws {
        #expect(try applied(.setAdultPreset(enabled: false)) == "Adult content was switched off")
        #expect(try applied(.setAdultPreset(enabled: true)) == "Adult content was switched on")
        #expect(try applied(.setEndEarlyWait(seconds: 0)) == "Sessions now end early without a wait")
        #expect(try applied(.setEndEarlyWait(seconds: 60)) == "The end-early wait is now 1 minute")
        #expect(try applied(.setLooseningCooldown(seconds: 30)) == "Changes now take effect without a cooldown")
        #expect(try applied(.setLooseningCooldown(seconds: 7_200)) == "The cooldown is now 2 hours")
    }

    @Test func schedules() throws {
        let shorter = Fixture.schedule("Work", lists: [], on: [.monday], from: 10, to: 16)
        #expect(try applied(.updateSchedule(scheduleID: workHours.id, definition: shorter))
            == "Work hours was changed to Mon · 10:00–16:00")
        #expect(try applied(.updateSchedule(scheduleID: UUID(), definition: shorter))
            == "Work was changed to Mon · 10:00–16:00")
        #expect(try applied(.deleteSchedule(scheduleID: workHours.id)) == "The schedule Work hours was deleted")
        #expect(try applied(.deleteSchedule(scheduleID: UUID())) == "A schedule was deleted")
        #expect(try applied(.addSchedule(definition: shorter)) == "The schedule “Work” was added")
    }

    @Test func limits() throws {
        let youTube = DailyLimit(id: UUID(), definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let raised = try Fixture.limit("YouTube", site: "youtube.com", minutes: 45)
        let moved = try Fixture.limit("YouTube", site: "x.com", minutes: 30)
        #expect(try applied(.updateLimit(limitID: youTube.id, definition: raised), limits: [youTube])
            == "The YouTube limit was raised to 45 min")
        #expect(try applied(.updateLimit(limitID: youTube.id, definition: moved), limits: [youTube])
            == "The YouTube limit now covers other sites")
        #expect(try applied(.updateLimit(limitID: UUID(), definition: raised)) == "A limit now allows 45 min a day")
        #expect(try applied(.deleteLimit(limitID: youTube.id), limits: [youTube]) == "The YouTube limit was deleted")
        #expect(try applied(.deleteLimit(limitID: UUID())) == "A limit was deleted")
        #expect(try applied(.addLimit(definition: raised)) == "The limit “YouTube” was added")
    }

    @Test func anAppliedLimitEditIsWordedByWhyItBlockedLess() throws {
        let youTube = DailyLimit(id: UUID(), definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let mixedRaise = try Fixture.limit("YouTube", lists: [], sites: ["youtube.com"], minutes: 45)
        #expect(try applied(.updateLimit(limitID: youTube.id, definition: mixedRaise), limits: [youTube])
            == "The YouTube limit was raised to 45 min", "its mixed form names the same site")
        let mixed = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Mixed", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)
        )
        let dropped = try Fixture.limit("Mixed", lists: [], sites: ["x.com"], minutes: 30)
        #expect(try applied(.updateLimit(limitID: mixed.id, definition: dropped), limits: [mixed])
            == "The Mixed limit now covers other sites")
        let droppedAndRaised = try Fixture.limit("Mixed", lists: [], sites: ["x.com"], minutes: 40)
        #expect(try applied(.updateLimit(limitID: mixed.id, definition: droppedAndRaised), limits: [mixed])
            == "The Mixed limit now covers other sites, with 40 min a day")
        let renamed = try Fixture.limit("Fun", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)
        #expect(try applied(.updateLimit(limitID: mixed.id, definition: renamed), limits: [mixed])
            == "The Mixed limit was changed")
    }

    @Test func anAppliedOpensEditIsWordedByWhyItBlockedLess() throws {
        let time = DailyLimit(id: UUID(), definition: try Fixture.limit("X", site: "x.com", minutes: 30))
        let opens = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        #expect(try applied(.updateLimit(limitID: time.id, definition: opens.definition), limits: [time])
            == "The X limit now counts opens")
        #expect(try applied(.updateLimit(limitID: opens.id, definition: time.definition), limits: [opens])
            == "The X limit now counts time")
        let more = try Fixture.opensLimit("X", site: "x.com", gapMinutes: 15)
        #expect(try applied(.updateLimit(limitID: opens.id, definition: more), limits: [opens])
            == "The X limit now allows more or longer opens")
        #expect(try applied(.updateLimit(limitID: UUID(), definition: more)) == "A limit now allows 5 opens a day")
    }
}
