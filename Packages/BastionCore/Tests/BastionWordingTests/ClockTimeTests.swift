import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// A time of day, written with the context's clock and in its time zone.
///
/// The British clock counts to 24 without a leading zero: `9:05`, `13:42`.
@Suite struct ClockTimeTests {
    @Test func aTwentyFourHourClock() throws {
        let date = try Fixture.date("2026-11-19T13:42:00Z")
        #expect(date.clockTime(in: try FixedContext.british()) == "13:42")
        #expect(try Fixture.date("2026-11-19T09:05:00Z").clockTime(in: try FixedContext.british()) == "9:05")
    }

    @Test func aTwelveHourClock() throws {
        let afternoon = try Fixture.date("2026-11-19T13:42:00Z")
        #expect(afternoon.clockTime(in: try FixedContext.american()) == FixedContext.twelveHour("1:42", "PM"))
        let morning = try Fixture.date("2026-11-19T09:05:00Z")
        #expect(morning.clockTime(in: try FixedContext.american()) == FixedContext.twelveHour("9:05", "AM"))
    }

    @Test func theTimeIsTheContextsLocalTime() throws {
        let date = try Fixture.date("2026-11-19T13:42:00Z")
        #expect(date.clockTime(in: try FixedContext.british(timeZone: "Asia/Tokyo")) == "22:42")
    }
}
