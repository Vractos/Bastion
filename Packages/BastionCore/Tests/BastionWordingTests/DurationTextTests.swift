import BastionWording
import Testing

/// Countdowns, durations in a sentence and short labels.
@Suite struct DurationTextTests {
    @Test(arguments: [
        (0.0, "0:00"), (-5.0, "0:00"), (59.4, "0:59"), (59.6, "1:00"), (2_262.0, "37:42"), (4_662.0, "1:17:42"),
    ])
    func aCountdownShowsHoursOnlyFromAnHourUp(seconds: Double, expected: String) {
        #expect(DurationText.text(forSeconds: seconds) == expected)
    }

    @Test func theLargeNumeralsSetTheSecondsApartFromAnHourUp() {
        let underAnHour = DurationText.numeralParts(forSeconds: 2_262)
        #expect(underAnHour.main == "37:42")
        #expect(underAnHour.smallSeconds == nil)
        let overAnHour = DurationText.numeralParts(forSeconds: 4_662)
        #expect(overAnHour.main == "1:17")
        #expect(overAnHour.smallSeconds == "42")
    }

    @Test func theLargeNumeralsRoundTheMinutesDownSoTheyAgreeWithTheSeconds() {
        let parts = DurationText.numeralParts(forSeconds: 4_650)
        #expect(parts.main == "1:17")
        #expect(parts.smallSeconds == "30")
    }

    @Test(arguments: [
        (0.0, "0 seconds"), (1.0, "1 second"), (2.0, "2 seconds"), (60.0, "1 minute"), (61.0, "1 minute 1 second"),
        (2_262.0, "37 minutes 42 seconds"), (3_600.0, "1 hour"), (7_322.0, "2 hours 2 minutes 2 seconds"),
    ])
    func theSpokenCountdownLeavesOutPartsThatAreZero(seconds: Double, expected: String) {
        #expect(DurationText.spokenText(forSeconds: seconds) == expected)
    }

    @Test(arguments: [(1_500.0, "25 min"), (3_000.0, "50 min"), (3_600.0, "1 h"), (5_400.0, "1 h 30")])
    func aButtonLabel(seconds: Double, expected: String) {
        #expect(DurationText.label(forDuration: seconds) == expected)
    }

    @Test(arguments: [
        (0.0, "0 minutes"), (60.0, "1 minute"), (120.0, "2 minutes"), (3_600.0, "1 hour"), (7_200.0, "2 hours"),
        (5_400.0, "1 h 30 min"), (86_400.0, "24 hours"), (90_000.0, "25 hours"), (172_800.0, "2 days"),
        (180_000.0, "50 hours"), (604_800.0, "7 days"),
    ])
    func aDurationInASentenceKeepsOneDayAsTwentyFourHours(seconds: Double, expected: String) {
        #expect(DurationText.words(forDuration: seconds) == expected)
    }

    @Test func aWaitUnderAMinuteHasNoWords() {
        #expect(DurationText.waitWords(forDuration: 0) == nil)
        #expect(DurationText.waitWords(forDuration: 59) == nil)
        #expect(DurationText.waitWords(forDuration: 60) == "1 minute")
        #expect(DurationText.waitWords(forDuration: 86_400) == "24 hours")
    }

    @Test(arguments: [(0.0, "No wait"), (59.0, "No wait"), (60.0, "1 min"), (600.0, "10 min"),
                      (43_200.0, "12 hours"), (86_400.0, "24 hours"), (604_800.0, "7 days")])
    func aCooldownSetting(seconds: Double, expected: String) {
        #expect(DurationText.settingValue(forDuration: seconds) == expected)
    }

    @Test(arguments: [
        (0.0, "1 min"), (1.0, "1 min"), (60.0, "1 min"), (61.0, "2 min"), (90.0, "2 min"), (3_599.0, "60 min"),
        (3_600.0, "1 h"), (5_400.0, "1 h"), (86_399.0, "23 h"),
    ])
    func aCoarseLabelNeverPromisesLessTimeThanIsLeft(seconds: Double, expected: String) {
        #expect(DurationText.coarseLabel(forRemaining: seconds) == expected)
    }

    @Test func aWaitAsAnAdjective() {
        #expect(DurationText.minuteAdjective(forDuration: 600) == "10-minute")
        #expect(DurationText.minuteAdjective(forDuration: 60) == "1-minute")
        #expect(DurationText.minuteAdjective(forDuration: 59) == nil)
    }

    @Test func theHelpOfADeleteButton() {
        #expect(DurationText.deletionHelp(isInstant: false, cooldown: 86_400) == "Takes 24 hours")
        #expect(DurationText.deletionHelp(isInstant: true, cooldown: 86_400) == "Deletes it at once")
        #expect(DurationText.deletionHelp(isInstant: false, cooldown: 30) == "Deletes it at once")
    }
}
