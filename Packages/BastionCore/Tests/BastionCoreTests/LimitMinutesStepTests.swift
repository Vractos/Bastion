import BastionCore
import Testing

@Suite struct LimitMinutesStepTests {
    @Test func stepsGoFromOneMultipleOfFiveToTheNext() {
        #expect(LimitMinutesStep.up(from: 15) == 20)
        #expect(LimitMinutesStep.down(from: 15) == 10)
    }

    @Test func aNumberBetweenTwoMultiplesGoesToTheNearestOneInThatDirection() {
        #expect(LimitMinutesStep.up(from: 12) == 15)
        #expect(LimitMinutesStep.down(from: 12) == 10)
        #expect(LimitMinutesStep.up(from: 14) == 15)
        #expect(LimitMinutesStep.down(from: 11) == 10)
    }

    @Test func theLowerEndIsOneAndTheWayBackUpFindsTheFivesAgain() {
        #expect(LimitMinutesStep.down(from: 5) == 1)
        #expect(LimitMinutesStep.down(from: 1) == 1)
        // Gotcha under test: not 6, 11, 16.
        #expect(LimitMinutesStep.up(from: 1) == 5)
        #expect(LimitMinutesStep.up(from: 5) == 10)
    }

    @Test func theUpperEndIsAWholeDay() {
        #expect(LimitMinutesStep.up(from: 1438) == 1440)
        #expect(LimitMinutesStep.up(from: 1440) == 1440)
        #expect(LimitMinutesStep.down(from: 1440) == 1435)
    }

    @Test func aNumberOutsideTheRangeComesBackToItsNearestEnd() {
        #expect(LimitMinutesStep.up(from: 0) == 1)
        #expect(LimitMinutesStep.down(from: 0) == 1)
        #expect(LimitMinutesStep.up(from: -3) == 1)
        #expect(LimitMinutesStep.up(from: 5000) == 1440)
        #expect(LimitMinutesStep.down(from: 5000) == 1440)
        #expect(LimitMinutesStep.down(from: .max) == 1440)
        #expect(LimitMinutesStep.up(from: .min) == 1)
    }

    @Test func everyStepStaysInsideTheRange() {
        for minutes in PolicyLimits.dailyLimitMinutes {
            #expect(PolicyLimits.dailyLimitMinutes.contains(LimitMinutesStep.up(from: minutes)))
            #expect(PolicyLimits.dailyLimitMinutes.contains(LimitMinutesStep.down(from: minutes)))
        }
    }
}

/// The same steps within another range: an open's minutes each.
extension LimitMinutesStepTests {
    private var range: ClosedRange<Int> { PolicyLimits.openMinutes }

    @Test func theLowerEndOfACustomRange() {
        #expect(LimitMinutesStep.down(from: 5, within: range) == 1)
        #expect(LimitMinutesStep.down(from: 1, within: range) == 1)
        #expect(LimitMinutesStep.up(from: 1, within: range) == 5)
        #expect(LimitMinutesStep.up(from: 12, within: range) == 15)
        #expect(LimitMinutesStep.down(from: 12, within: range) == 10)
    }

    @Test func theUpperEndOfACustomRange() {
        #expect(LimitMinutesStep.up(from: 238, within: range) == 240)
        #expect(LimitMinutesStep.up(from: 240, within: range) == 240)
        #expect(LimitMinutesStep.down(from: 240, within: range) == 235)
    }

    @Test func aNumberOutsideACustomRangeComesBackToItsNearestEnd() {
        #expect(LimitMinutesStep.up(from: 0, within: range) == 1)
        #expect(LimitMinutesStep.down(from: 0, within: range) == 1)
        #expect(LimitMinutesStep.up(from: 300, within: range) == 240)
        #expect(LimitMinutesStep.down(from: 1440, within: range) == 240)
        #expect(LimitMinutesStep.up(from: .min, within: range) == 1)
        #expect(LimitMinutesStep.down(from: .max, within: range) == 240)
    }

    @Test func aRangeThatDoesNotEndOnAFive() {
        #expect(LimitMinutesStep.up(from: 10, within: 3...12) == 12)
        #expect(LimitMinutesStep.down(from: 5, within: 3...12) == 3)
        #expect(LimitMinutesStep.down(from: 4, within: 3...12) == 3)
    }

    @Test func theDailyFunctionsAreTheDailyRange() {
        for minutes in [-3, 0, 1, 5, 12, 1438, 1440, 5000] {
            #expect(LimitMinutesStep.up(from: minutes) == LimitMinutesStep.up(from: minutes, within: PolicyLimits.dailyLimitMinutes))
            #expect(LimitMinutesStep.down(from: minutes)
                == LimitMinutesStep.down(from: minutes, within: PolicyLimits.dailyLimitMinutes))
        }
    }

    @Test func everyStepStaysInsideACustomRange() {
        for minutes in range {
            #expect(range.contains(LimitMinutesStep.up(from: minutes, within: range)))
            #expect(range.contains(LimitMinutesStep.down(from: minutes, within: range)))
        }
    }
}
