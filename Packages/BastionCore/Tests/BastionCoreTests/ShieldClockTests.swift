import BastionCore
import Testing

/// Which clock the shield is told to use, read from a locale's preferred hour pattern.
@Suite struct ShieldClockTests {
    @Test(arguments: ["h a", "h:mm a", "Bh時", "aK時", "K:mm a"])
    func anHourThatCountsToTwelveIsTheTwelveHourClock(pattern: String) {
        #expect(ShieldClock(hourPattern: pattern) == .twelveHour)
    }

    @Test(arguments: ["HH", "H時", "HH:mm", "k:mm"])
    func anHourThatCountsToTwentyFourIsTheTwentyFourHourClock(pattern: String) {
        #expect(ShieldClock(hourPattern: pattern) == .twentyFourHour)
    }

    @Test(arguments: ["HH 'Uhr'", "HH 'h'", "'h' HH", "HH 'o''clock'"])
    func lettersInQuotesAreNotTheHour(pattern: String) {
        #expect(ShieldClock(hourPattern: pattern) == .twentyFourHour)
    }

    @Test func aPatternWithoutAnHourGivesTheTwentyFourHourClock() {
        #expect(ShieldClock(hourPattern: "") == .twentyFourHour)
        #expect(ShieldClock(hourPattern: "'h' mm") == .twentyFourHour)
    }
}
