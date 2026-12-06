import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// The words of the alert that confirms deleting a list.
@Suite struct ListDeletionTextTests {
    private let socialID = UUID()
    private let videoID = UUID()

    private func list(sites: [String]) throws -> BlockList {
        BlockList(id: socialID, name: "Social", rules: try sites.map { try Fixture.rule($0) })
    }

    private func schedule(_ name: String, lists: Set<UUID>) -> Schedule {
        Schedule(id: UUID(), definition: Fixture.schedule(name, lists: lists, on: Weekday.workdays, from: 9, to: 18))
    }

    private func text(
        deleting list: BlockList, schedules: [Schedule] = [], limits: [DailyLimit] = [],
        cooldown: TimeInterval = PolicyLimits.defaultLooseningCooldown, locale: String = "en_GB"
    ) -> ListDeletionText {
        let picture = StatusPicture(
            lists: [list], cooldowns: Cooldowns(loosening: cooldown), schedules: schedules,
            limits: limits.map { StatusPicture.limit($0, used: 0) }
        )
        let context = WordingContext(locale: Locale(identifier: locale))
        return ListDeletionText(deleting: list, in: picture.snapshot, context: context)
    }

    @Test func aListWithSitesWaitsForTheCooldown() throws {
        let alert = text(deleting: try list(sites: ["x.com", "reddit.com"]))
        #expect(alert.title == "Delete “Social”?")
        #expect(alert.deleteButtonTitle == "Delete in 24 hours")
        #expect(alert.message == "It has 2 sites, so deleting it takes 24 hours. "
            + "Until then it blocks exactly as it does now. After that, it stops blocking these sites.")
    }

    @Test func oneSiteIsSingular() throws {
        let alert = text(deleting: try list(sites: ["x.com"]))
        #expect(alert.message.hasPrefix("It has 1 site, so deleting it takes 24 hours."))
    }

    @Test func aCooldownUnderAMinuteDeletesAtOnce() throws {
        let alert = text(deleting: try list(sites: ["x.com"]), cooldown: 30)
        #expect(alert.deleteButtonTitle == "Delete")
        #expect(alert.message == "It has 1 site, and it is deleted right away.")
    }

    @Test func anEmptyListGoesAtOnce() throws {
        let alert = text(deleting: try list(sites: []))
        #expect(alert.deleteButtonTitle == "Delete")
        #expect(alert.message == "It has no sites, so it is deleted right away.")
    }

    @Test func theSchedulesThatStopAreNamed() throws {
        let workHours = schedule("Work hours", lists: [socialID, videoID])
        let alert = text(deleting: try list(sites: ["x.com"]), schedules: [workHours])
        #expect(alert.message.hasSuffix("After that, Work hours stops blocking these sites."))
    }

    @Test func schedulesLeftWithoutListsAreNamedAsTheRegionJoinsThem() throws {
        let schedules = [
            schedule("Work hours", lists: [socialID]),
            schedule("Evenings", lists: [socialID]),
            schedule("Weekends", lists: [socialID]),
        ]
        let british = text(deleting: try list(sites: []), schedules: schedules)
        #expect(british.message == "It has no sites, so it is deleted right away. "
            + "Work hours, Evenings and Weekends stop using it. "
            + "Work hours, Evenings and Weekends will have no lists left.")
        let american = text(deleting: try list(sites: []), schedules: schedules, locale: "en_US")
        #expect(american.message.hasSuffix("Work hours, Evenings, and Weekends will have no lists left."))
    }

    @Test(arguments: [(1, "Its daily limit is deleted too."), (2, "Its 2 daily limits are deleted too.")])
    func theLimitsOnTheListGoToo(count: Int, sentence: String) throws {
        let limits = (0..<count).map { index in
            DailyLimit(id: UUID(), definition: Fixture.limit("Social \(index)", list: socialID, minutes: 30))
        }
        let alert = text(deleting: try list(sites: ["x.com"]), limits: limits)
        #expect(alert.message.hasSuffix(sentence))
    }

    @Test(arguments: [
        (1, "The “Mixed 0” limit keeps its other sites."), (2, "2 daily limits keep their other sites."),
    ])
    func theLimitsThatKeepOtherSitesAreNamed(count: Int, sentence: String) throws {
        let limits = try (0..<count).map { index in
            DailyLimit(
                id: UUID(),
                definition: try Fixture.limit("Mixed \(index)", lists: [socialID], sites: ["reddit.com"], minutes: 30)
            )
        }
        let alert = text(deleting: try list(sites: ["x.com"]), limits: limits)
        #expect(alert.message.hasSuffix(" " + sentence))
        #expect(!alert.message.contains("deleted too"))
    }

    @Test func aDeletedLimitComesBeforeOneThatKeepsItsOtherSites() throws {
        let limits = [
            DailyLimit(
                id: UUID(), definition: try Fixture.limit("Mixed", lists: [socialID, videoID], sites: [], minutes: 30)
            ),
            DailyLimit(id: UUID(), definition: Fixture.limit("Social", list: socialID, minutes: 30)),
        ]
        let alert = text(deleting: try list(sites: ["x.com"]), limits: limits)
        #expect(alert.message.hasSuffix("Its daily limit is deleted too. The “Mixed” limit keeps its other sites."))
    }
}
