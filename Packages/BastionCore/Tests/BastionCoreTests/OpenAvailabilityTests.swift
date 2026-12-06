import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct OpenAvailabilityTests {
    private let end = Date(timeIntervalSince1970: 1_800_000_000)
    private let gapEnd = Date(timeIntervalSince1970: 1_800_001_800)

    private func status(
        _ opens: OpensStatus?, count: Int = 5, id: UUID = UUID(), site: String = "x.com"
    ) throws -> LimitStatus {
        LimitStatus(
            limit: DailyLimit(id: id, definition: try Fixture.opensLimit("X", site: site, count: count)),
            usedSeconds: 0, isUsedUp: false, opens: opens
        )
    }

    private func opens(used: Int, endsAt openEnd: Date? = nil, gapUntil next: Date? = nil) -> OpensStatus {
        OpensStatus(used: used, openEndTime: openEnd, nextOpenTime: next)
    }

    private func blocks(_ sources: [ActiveBlocks.Source], preset: Bool = false) -> ActiveBlocks {
        ActiveBlocks(sources: sources, includesAdultPreset: preset)
    }

    // MARK: - The limit's own state

    @Test func aLimitOfTimeIsNotAnOpensLimit() throws {
        let time = LimitStatus(
            limit: DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit()), usedSeconds: 0, isUsedUp: false
        )
        #expect(OpenAvailability.of(time) == .notAnOpensLimit)
        #expect(OpenAvailability.of(time, sites: [try Fixture.domain("youtube.com")], activeBlocks: blocks([]))
            == .notAnOpensLimit)
    }

    @Test func theOwnStateIsJudgedInAFixedOrder() throws {
        #expect(OpenAvailability.of(try status(opens(used: 5, endsAt: end, gapUntil: gapEnd))) == .running(until: end))
        #expect(OpenAvailability.of(try status(opens(used: 5, gapUntil: gapEnd))) == .noneLeft, "none left before the gap")
        #expect(OpenAvailability.of(try status(opens(used: 2, gapUntil: gapEnd))) == .waitingForGap(until: gapEnd))
        #expect(OpenAvailability.of(try status(opens(used: 2))) == .available)
        #expect(OpenAvailability.of(try status(opens(used: 0))) == .available)
    }

    @Test func aMissingOpensStatusHasNoneLeft() throws {
        #expect(OpenAvailability.of(try status(nil)) == .noneLeft)
    }

    @Test func theOwnStateComesBeforeTheSites() throws {
        let running = try status(opens(used: 1, endsAt: end))
        #expect(OpenAvailability.of(running, sites: [], activeBlocks: blocks([])) == .running(until: end))
    }

    // MARK: - The sites

    @Test func noSitesIsNothingToOpen() throws {
        #expect(OpenAvailability.of(try status(opens(used: 0)), sites: [], activeBlocks: blocks([])) == .nothingToOpen)
    }

    @Test(arguments: [
        BlockReason.session(sessionID: UUID(), listID: UUID()),
        .sessionSite(sessionID: UUID()),
        .alwaysOn,
        .dailyLimit(limitID: UUID()),
        .opensLimit(limitID: UUID()),
        .schedule(scheduleID: UUID(), listID: UUID()),
    ])
    func anotherSourceOverEverySiteBlocksItElsewhere(reason: BlockReason) throws {
        let limit = try status(opens(used: 0))
        let sites = [try Fixture.domain("x.com"), try Fixture.domain("www.x.com")]
        let other = ActiveBlocks.Source(reason: reason, rules: [try Fixture.rule("x.com")])
        #expect(OpenAvailability.of(limit, sites: sites, activeBlocks: blocks([other])) == .blockedElsewhere)
    }

    @Test func oneSiteLeftUncoveredIsWorthAnOpen() throws {
        let limit = try status(opens(used: 0))
        let sites = [try Fixture.domain("x.com"), try Fixture.domain("reddit.com")]
        let session = ActiveBlocks.Source(
            reason: .sessionSite(sessionID: UUID()), rules: [try Fixture.rule("x.com")]
        )
        #expect(OpenAvailability.of(limit, sites: sites, activeBlocks: blocks([session])) == .available)
    }

    @Test func theLimitsOwnBlockIsIgnored() throws {
        let id = UUID()
        let limit = try status(opens(used: 0), id: id)
        let own = ActiveBlocks.Source(reason: .opensLimit(limitID: id), rules: [try Fixture.rule("x.com")])
        #expect(OpenAvailability.of(limit, sites: [try Fixture.domain("x.com")], activeBlocks: blocks([own]))
            == .available)
    }

    @Test func thePresetIsNotCounted() throws {
        let limit = try status(opens(used: 0))
        #expect(OpenAvailability.of(limit, sites: [try Fixture.domain("x.com")], activeBlocks: blocks([], preset: true))
            == .available)
    }

    // MARK: - The daemon's refusal

    @Test func onlyAnOpenAndAGapEndAtATime() {
        #expect(OpenAvailability.running(until: end).endTime == end)
        #expect(OpenAvailability.waitingForGap(until: gapEnd).endTime == gapEnd)
        for timeless in [OpenAvailability.available, .notAnOpensLimit, .noneLeft, .nothingToOpen, .blockedElsewhere] {
            #expect(timeless.endTime == nil)
        }
    }

    @Test func eachCaseHasItsRefusal() {
        let id = UUID()
        let cases: [(OpenAvailability, PolicyError?)] = [
            (.available, nil),
            (.notAnOpensLimit, .notAnOpensLimit(limitID: id)),
            (.running(until: end), .openAlreadyRunning),
            (.noneLeft, .noOpensLeft),
            (.waitingForGap(until: gapEnd), .waitingForGap),
            (.nothingToOpen, .nothingToChange),
            (.blockedElsewhere, .blockedForAnotherReason),
        ]
        for (availability, refusal) in cases {
            #expect(availability.refusal(limitID: id) == refusal, "\(availability)")
        }
    }

    // MARK: - Coverage

    @Test func coverageIsJudgedByEachSitesOwnDomain() throws {
        let only = ActiveBlocks.Source(reason: .alwaysOn, rules: [try Fixture.rule("x.com", .domainOnly)])
        let active = blocks([only])
        #expect(active.blocksEvery([try Fixture.domain("x.com")], besides: .opensLimit(limitID: UUID())))
        #expect(!active.blocksEvery([try Fixture.domain("api.x.com")], besides: .opensLimit(limitID: UUID())))
        #expect(!active.blocksEvery([], besides: .opensLimit(limitID: UUID())), "no sites")
        #expect(!active.blocksEvery([try Fixture.domain("x.com")], besides: .alwaysOn))
    }
}
