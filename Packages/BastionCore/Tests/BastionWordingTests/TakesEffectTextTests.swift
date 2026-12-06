import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// When a waiting change applies, named by its day: today, tomorrow, a weekday or a date.
@Suite struct TakesEffectTextTests {
    /// The wait in each line is counted from the context's moment, a Thursday at 10:00 UTC.
    private func pending(at iso: String) throws -> PendingChangeStatus {
        PendingChangeStatus(id: UUID(), change: .setAdultPreset(enabled: false), takesEffectAt: try Fixture.date(iso))
    }

    @Test func today() throws {
        let change = try pending(at: "2026-11-19T13:42:00Z")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.british())
            == "Takes effect today at 13:42 · in 3 h")
    }

    /// The status carries no time left: the wait is counted from the moment the line is
    /// written for, so it goes down while the same status is shown.
    @Test func theWaitCountsDownFromTheContextsMoment() throws {
        let change = try pending(at: "2026-11-19T13:42:00Z")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.british(at: "2026-11-19T12:00:00Z"))
            == "Takes effect today at 13:42 · in 1 h")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.british(at: "2026-11-19T13:40:30Z"))
            == "Takes effect today at 13:42 · in 2 min")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.british(at: "2026-11-19T13:43:00Z"))
            == "Takes effect today at 13:42 · in 1 min")
    }

    @Test func tomorrow() throws {
        let change = try pending(at: "2026-11-20T09:42:00Z")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.american())
            == "Takes effect tomorrow at \(FixedContext.twelveHour("9:42", "AM")) · in 23 h")
    }

    @Test func aWeekdayWithinTheWeekAndWholeDaysFromTwo() throws {
        let change = try pending(at: "2026-11-22T10:00:00Z")
        #expect(TakesEffectText.text(for: change, in: try FixedContext.british())
            == "Takes effect on Sunday at 10:00 · in 3 d")
    }

    @Test func sevenDaysAwayIsADateNotTodaysWeekday() throws {
        let sixDays = try pending(at: "2026-11-25T10:00:00Z")
        #expect(TakesEffectText.text(for: sixDays, in: try FixedContext.british())
            == "Takes effect on Wednesday at 10:00 · in 6 d")
        let sevenDays = try pending(at: "2026-11-26T10:00:00Z")
        #expect(TakesEffectText.text(for: sevenDays, in: try FixedContext.british())
            == "Takes effect on 26 Nov at 10:00 · in 7 d")
        #expect(TakesEffectText.text(for: sevenDays, in: try FixedContext.american())
            == "Takes effect on Nov 26 at \(FixedContext.twelveHour("10:00", "AM")) · in 7 d")
    }

    @Test func todayAndTomorrowAreTheContextsDays() throws {
        // 16:00 UTC on the 19th is 01:00 on the 20th in Tokyo, where it is already 19:00 now.
        let change = try pending(at: "2026-11-19T16:00:00Z")
        let tokyo = try FixedContext.british(timeZone: "Asia/Tokyo")
        #expect(TakesEffectText.text(for: change, in: tokyo) == "Takes effect tomorrow at 1:00 · in 6 h")
    }
}
