import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct WeekMomentTests {
    private func moment(_ iso: String, utcOffsetHours: Int = 0) throws -> WeekMoment {
        WeekMoment(secondsSince1970: try Fixture.date(iso).timeIntervalSince1970, utcOffset: utcOffsetHours * 3_600)
    }

    @Test func theFirstDayOfUnixTimeWasAThursday() {
        #expect(WeekMoment(secondsSince1970: 0, utcOffset: 0) == WeekMoment(weekday: .thursday, minuteOfDay: 0))
    }

    @Test func aKnownDateGivesItsWeekdayAndMinute() throws {
        #expect(try moment("2026-11-20T03:30:00Z") == WeekMoment(weekday: .friday, minuteOfDay: 3 * 60 + 30))
        #expect(try moment("2026-11-22T23:59:59Z") == WeekMoment(weekday: .sunday, minuteOfDay: 23 * 60 + 59))
    }

    @Test func theOffsetCanMoveTheMomentToAnotherDay() throws {
        #expect(try moment("2026-11-20T03:30:00Z", utcOffsetHours: -3) == WeekMoment(weekday: .friday, minuteOfDay: 30))
        #expect(
            try moment("2026-11-20T03:30:00Z", utcOffsetHours: -4)
                == WeekMoment(weekday: .thursday, minuteOfDay: 23 * 60 + 30)
        )
        #expect(
            try moment("2026-11-20T23:30:00Z", utcOffsetHours: 9)
                == WeekMoment(weekday: .saturday, minuteOfDay: 8 * 60 + 30)
        )
    }

    @Test func timeBefore1970CountsBackwards() {
        #expect(
            WeekMoment(secondsSince1970: -1, utcOffset: 0) == WeekMoment(weekday: .wednesday, minuteOfDay: 23 * 60 + 59)
        )
    }

    @Test func weekdaysWrapAround() {
        #expect(Weekday.sunday.previous == .saturday)
        #expect(Weekday.saturday.advanced(by: 1) == .sunday)
        #expect(Weekday.monday.advanced(by: 13) == .sunday)
        #expect(Weekday.monday.advanced(by: -2) == .saturday)
    }
}
