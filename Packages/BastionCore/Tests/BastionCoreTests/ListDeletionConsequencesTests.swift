import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct ListDeletionConsequencesTests {
    private func schedule(_ name: String, lists: Set<UUID>) -> Schedule {
        Schedule(id: UUID(), definition: Fixture.schedule(name, lists: lists, on: Weekday.workdays, from: 9, to: 18))
    }

    @Test func aListWithSitesWaitsAndAnEmptyOneDoesNot() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let empty = BlockList(id: UUID(), name: "Reading")
        #expect(ListDeletionConsequences(deleting: social, schedules: [], limits: []).waitsForCooldown)
        #expect(!ListDeletionConsequences(deleting: empty, schedules: [], limits: []).waitsForCooldown)
    }

    @Test func namesTheSchedulesThatLoseTheListAndThoseLeftWithNone() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let video = BlockList(id: UUID(), name: "Video", rules: [try Fixture.rule("youtube.com")])
        let workHours = schedule("Work hours", lists: [social.id])
        let evenings = schedule("Evenings", lists: [social.id, video.id])
        let weekends = schedule("Weekends", lists: [video.id])

        let consequences = ListDeletionConsequences(
            deleting: social, schedules: [workHours, evenings, weekends], limits: []
        )
        #expect(consequences.schedulesLosingList == [workHours, evenings])
        #expect(consequences.schedulesLeftWithoutLists == [workHours])
        #expect(consequences.deletedLimits.isEmpty)
    }

    @Test func aScheduleThatKeepsSitesOfItsOwnIsNotLeftEmpty() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let workHours = Schedule(
            id: UUID(),
            definition: Fixture.schedule(
                "Work hours", lists: [social.id], rules: [try Fixture.rule("reddit.com")], on: Weekday.workdays,
                from: 9, to: 18
            )
        )
        let consequences = ListDeletionConsequences(deleting: social, schedules: [workHours], limits: [])
        #expect(consequences.schedulesLosingList == [workHours])
        #expect(consequences.schedulesLeftWithoutLists.isEmpty)
    }

    @Test func aLimitOnTheWholeListGoesWithItAndASiteLimitStays() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let onList = DailyLimit(id: UUID(), definition: Fixture.limit("Social", list: social.id, minutes: 30))
        let onSite = DailyLimit(id: UUID(), definition: try Fixture.limit("X", site: "x.com", minutes: 10))
        let onOtherList = DailyLimit(id: UUID(), definition: Fixture.limit("Video", list: UUID(), minutes: 20))

        let consequences = ListDeletionConsequences(
            deleting: social, schedules: [], limits: [onList, onSite, onOtherList]
        )
        #expect(consequences.deletedLimits == [onList])
        #expect(consequences.limitsLosingList.isEmpty)
    }

    @Test func aMixedLimitLosesTheListOrGoesWithItWhenNothingIsLeft() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let video = UUID()
        let onlyList = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Only", lists: [social.id], sites: [], minutes: 30)
        )
        let withSite = DailyLimit(
            id: UUID(),
            definition: try Fixture.limit("With site", lists: [social.id], sites: ["reddit.com"], minutes: 30)
        )
        let withList = DailyLimit(
            id: UUID(), definition: try Fixture.limit("With list", lists: [social.id, video], sites: [], minutes: 30)
        )
        let untouched = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Untouched", lists: [video], sites: ["x.com"], minutes: 30)
        )

        let consequences = ListDeletionConsequences(
            deleting: social, schedules: [], limits: [onlyList, withSite, withList, untouched]
        )
        #expect(consequences.deletedLimits == [onlyList])
        #expect(consequences.limitsLosingList == [withSite, withList])
    }

    @Test func aMixedLimitAfterTheListIsGoneKeepsTheRest() throws {
        let social = UUID()
        let video = UUID()
        let mixed = try Fixture.limit("Mixed", lists: [social, video], sites: ["x.com"], minutes: 30)
        let expected = try Fixture.limit("Mixed", lists: [video], sites: ["x.com"], minutes: 30)
        #expect(ListDeletion.limit(mixed, afterDeleting: social) == expected)
        #expect(ListDeletion.limit(mixed, afterDeleting: UUID()) == mixed)
        let site = try Fixture.limit("X", site: "x.com", minutes: 10)
        #expect(ListDeletion.limit(site, afterDeleting: social) == site)
    }

    @Test func aListNothingUsesHasNoConsequencesBeyondItsOwnSites() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let other = schedule("Weekends", lists: [UUID()])
        let consequences = ListDeletionConsequences(deleting: social, schedules: [other], limits: [])
        #expect(consequences.schedulesLosingList.isEmpty)
        #expect(consequences.schedulesLeftWithoutLists.isEmpty)
        #expect(consequences.deletedLimits.isEmpty)
    }
}
