import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct LocalDayTests {
    private func day(_ iso: String, utcOffsetHours: Int = 0) throws -> Int {
        LocalDay.number(
            secondsSince1970: try Fixture.date(iso).timeIntervalSince1970, utcOffset: utcOffsetHours * 3_600
        )
    }

    @Test func daysAreCountedFromTheStartOfUnixTime() {
        #expect(LocalDay.number(secondsSince1970: 0, utcOffset: 0) == 0)
        #expect(LocalDay.number(secondsSince1970: 86_399.9, utcOffset: 0) == 0)
        #expect(LocalDay.number(secondsSince1970: 86_400, utcOffset: 0) == 1)
        #expect(LocalDay.number(secondsSince1970: -1, utcOffset: 0) == -1)
    }

    @Test func theNumberGoesUpByOneAtLocalMidnight() throws {
        let before = try day("2026-11-20T02:59:59Z", utcOffsetHours: -3)
        let after = try day("2026-11-20T03:00:00Z", utcOffsetHours: -3)
        #expect(after == before + 1)
        #expect(try day("2026-11-21T02:59:59Z", utcOffsetHours: -3) == after)
    }

    @Test func theSameMomentCanBeTwoDifferentDays() throws {
        let inLondon = try day("2026-11-20T23:30:00Z")
        #expect(try day("2026-11-20T23:30:00Z", utcOffsetHours: 9) == inLondon + 1)
        #expect(try day("2026-11-20T23:30:00Z", utcOffsetHours: -3) == inLondon)
        #expect(try day("2026-11-20T01:30:00Z", utcOffsetHours: -3) == inLondon - 1)
    }

    @Test func theSecondsIntoTheDayStartOverAtLocalMidnight() throws {
        func secondsIntoDay(_ iso: String, utcOffsetHours: Int) throws -> Double {
            LocalDay.secondsIntoDay(
                secondsSince1970: try Fixture.date(iso).timeIntervalSince1970, utcOffset: utcOffsetHours * 3_600
            )
        }
        #expect(try secondsIntoDay("2026-11-20T02:59:59Z", utcOffsetHours: -3) == 86_399)
        #expect(try secondsIntoDay("2026-11-20T03:00:00Z", utcOffsetHours: -3) == 0)
        #expect(try secondsIntoDay("2026-11-20T12:00:30Z", utcOffsetHours: 9) == 21 * 3_600 + 30)
        #expect(LocalDay.secondsIntoDay(secondsSince1970: 0.25, utcOffset: 0) == 0.25)
        #expect(LocalDay.secondsIntoDay(secondsSince1970: -1, utcOffset: 0) == 86_399, "before 1970 as well")
    }

    @Test func itAgreesWithTheWeekdayOfTheSameMoment() throws {
        // Day 0 was a Thursday, so the weekday is the day number counted on from Thursday.
        let seconds = try Fixture.date("2026-11-22T23:59:59Z").timeIntervalSince1970
        for offset in [-12 * 3_600, -3 * 3_600, 0, 5 * 3_600 + 1_800, 14 * 3_600] {
            let number = LocalDay.number(secondsSince1970: seconds, utcOffset: offset)
            let moment = WeekMoment(secondsSince1970: seconds, utcOffset: offset)
            #expect(moment.weekday == Weekday.thursday.advanced(by: number))
        }
    }
}
