import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct LimitStatusTests {
    private func status(usedSeconds: Double, of minutes: Int = 30) throws -> LimitStatus {
        let definition = try Fixture.limit("YouTube", site: "youtube.com", minutes: minutes)
        return LimitStatus(
            limit: DailyLimit(id: UUID(), definition: definition),
            usedSeconds: usedSeconds,
            isUsedUp: usedSeconds >= definition.secondsPerDay
        )
    }

    @Test func partOfTheBudgetIsUsed() throws {
        let partly = try status(usedSeconds: 12 * 60)
        #expect(partly.usedFraction == 0.4)
        #expect(partly.usedMinutes == 12)
        #expect(partly.remainingMinutes == 18)
    }

    @Test func nothingIsUsed() throws {
        let unused = try status(usedSeconds: 0)
        #expect(unused.usedFraction == 0)
        #expect(unused.usedMinutes == 0)
        #expect(unused.remainingMinutes == 30)
    }

    @Test func aStartedMinuteStillCountsAsLeft() throws {
        let almost = try status(usedSeconds: 29 * 60 + 59)
        #expect(almost.usedMinutes == 29)
        #expect(almost.remainingMinutes == 1)
        #expect(!almost.isUsedUp)
    }

    @Test func aUsedUpBudgetHasNothingLeft() throws {
        let usedUp = try status(usedSeconds: 30 * 60)
        #expect(usedUp.usedFraction == 1)
        #expect(usedUp.usedMinutes == 30)
        #expect(usedUp.remainingMinutes == 0)
    }

    @Test func usageAboveALoweredBudgetIsShownAsTheBudget() throws {
        // Twenty minutes were used, then the limit was lowered to fifteen.
        let lowered = try status(usedSeconds: 20 * 60, of: 15)
        #expect(lowered.usedFraction == 1)
        #expect(lowered.usedMinutes == 15)
        #expect(lowered.remainingMinutes == 0)
    }

    @Test func theSecondsLeftNeverGoBelowZero() throws {
        #expect(try status(usedSeconds: 0).remainingSeconds == 1_800)
        #expect(try status(usedSeconds: 25 * 60 + 0.5).remainingSeconds == 299.5)
        #expect(try status(usedSeconds: 30 * 60).remainingSeconds == 0)
        #expect(try status(usedSeconds: 20 * 60, of: 15).remainingSeconds == 0, "a lowered limit")
    }

    @Test func aUsedUpBudgetIsNamedBeforeUnmeasuredUsage() throws {
        let open = try status(usedSeconds: 12 * 60)
        let usedUp = try status(usedSeconds: 30 * 60)
        #expect(open.blockReason(isUsageMeasured: true) == nil)
        #expect(open.blockReason(isUsageMeasured: false) == .usageUnmeasured(limitID: open.id))
        #expect(usedUp.blockReason(isUsageMeasured: true) == .dailyLimit(limitID: usedUp.id))
        #expect(usedUp.blockReason(isUsageMeasured: false) == .dailyLimit(limitID: usedUp.id))
    }

    @Test func itIsIdentifiedByItsLimit() throws {
        let status = try status(usedSeconds: 0)
        #expect(status.id == status.limit.id)
    }

    // MARK: - Opens a day

    private func opensStatus(count: Int = 5, _ opens: OpensStatus?, isUsedUp: Bool = false) throws -> LimitStatus {
        LimitStatus(
            limit: DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com", count: count)),
            usedSeconds: 0, isUsedUp: isUsedUp, opens: opens
        )
    }

    @Test func anOpensLimitIsBlockedUnlessAnOpenRunsWhetherOrNotUsageIsMeasured() throws {
        let end = try Fixture.date("2026-11-21T14:00:00Z")
        let running = try opensStatus(OpensStatus(used: 1, openEndTime: end, nextOpenTime: nil))
        let idle = try opensStatus(OpensStatus(used: 1, openEndTime: nil, nextOpenTime: nil))
        let unknown = try opensStatus(nil)
        for isUsageMeasured in [true, false] {
            #expect(running.blockReason(isUsageMeasured: isUsageMeasured) == nil)
            #expect(idle.blockReason(isUsageMeasured: isUsageMeasured) == .opensLimit(limitID: idle.id))
            #expect(unknown.blockReason(isUsageMeasured: isUsageMeasured) == .opensLimit(limitID: unknown.id))
        }
    }

    @Test func opensLeft() throws {
        #expect(try opensStatus(OpensStatus(used: 0, openEndTime: nil, nextOpenTime: nil)).opensLeft == 5)
        #expect(try opensStatus(OpensStatus(used: 2, openEndTime: nil, nextOpenTime: nil)).opensLeft == 3)
        #expect(try opensStatus(OpensStatus(used: 5, openEndTime: nil, nextOpenTime: nil)).opensLeft == 0)
        #expect(try opensStatus(count: 3, OpensStatus(used: 5, openEndTime: nil, nextOpenTime: nil)).opensLeft == 0,
                "a lowered count")
        #expect(try opensStatus(nil).opensLeft == 0, "a missing status reads as none left")
        #expect(try status(usedSeconds: 0).opensLeft == 0, "time a day has no opens")
    }

    @Test func theBarOfAnOpensLimitFillsWithItsOpens() throws {
        #expect(try opensStatus(OpensStatus(used: 0, openEndTime: nil, nextOpenTime: nil)).usedFraction == 0)
        #expect(try opensStatus(OpensStatus(used: 2, openEndTime: nil, nextOpenTime: nil)).usedFraction == 0.4)
        #expect(try opensStatus(count: 3, OpensStatus(used: 5, openEndTime: nil, nextOpenTime: nil)).usedFraction == 1)
        #expect(try opensStatus(nil).usedFraction == 1)
    }

    @Test func anOpensLimitIsUsedUpAsTheDaemonSays() throws {
        let opens = OpensStatus(used: 5, openEndTime: nil, nextOpenTime: nil)
        #expect(try opensStatus(opens, isUsedUp: true).isUsedUp)
        #expect(try !opensStatus(opens, isUsedUp: false).isUsedUp)
    }
}
