import Foundation
import Testing

@testable import BastionEngine

@Suite struct TrustedClockTests {
    private var fake = FakeClock()

    private mutating func clockAfter(_ steps: (inout FakeClock) -> Void) -> TrustedClock {
        var clock = TrustedClock(startingAt: fake.reading)
        steps(&fake)
        clock.advance(to: fake.reading)
        return clock
    }

    @Test mutating func followsTheContinuousClock() {
        let clock = clockAfter { $0.pass(20 * minute) }
        #expect(clock.now.seconds == 20 * minute)
    }

    @Test mutating func saysHowMuchTimeEachStepAdded() {
        var clock = TrustedClock(startingAt: fake.reading)
        fake.pass(7)
        #expect(clock.advance(to: fake.reading) == 7)
        fake.setWallClock(forwardBy: 5 * hour)
        #expect(clock.advance(to: fake.reading) == 0)
        fake.reboot(after: 45 * minute)
        #expect(clock.advance(to: fake.reading) == 45 * minute)
    }

    @Test mutating func ignoresTheWallClockBeingSetForward() {
        let clock = clockAfter {
            $0.pass(1 * minute)
            $0.setWallClock(forwardBy: 5 * hour)
        }
        #expect(clock.now.seconds == 1 * minute)
    }

    @Test mutating func ignoresTheWallClockBeingSetBack() {
        let clock = clockAfter {
            $0.pass(10 * minute)
            $0.setWallClock(forwardBy: -3 * hour)
        }
        #expect(clock.now.seconds == 10 * minute)
    }

    @Test mutating func measuresARestartWithTheWallClock() {
        let clock = clockAfter { $0.reboot(after: 45 * minute) }
        #expect(clock.now.seconds == 45 * minute)
    }

    @Test mutating func neverRunsBackwardsAcrossARestart() {
        let clock = clockAfter { $0.reboot(after: -6 * hour) }
        #expect(clock.now.seconds == 0)
    }

    @Test mutating func reportsDeadlinesOnTheWallClock() {
        let clock = clockAfter { $0.pass(10 * minute) }
        let deadline = TrustedInstant(seconds: 50 * minute)
        #expect(clock.wallTime(of: deadline) == fake.wallTime + 40 * minute)
        #expect(!clock.hasReached(deadline))
        #expect(clock.hasReached(TrustedInstant(seconds: 10 * minute)))
    }
}
