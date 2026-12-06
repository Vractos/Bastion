import BastionCore
import Foundation
import Testing

/// The refusals that only say a request had been carried out before, which the app does not
/// report.
@Suite struct AlreadyDoneTests {
    @Test func aRepeatedCancelOrKeepIsAlreadyDone() {
        #expect(PolicyError.unknownPendingChange(id: UUID()).onlySaysAlreadyDone(.cancelPendingChange(id: UUID())))
        #expect(PolicyError.nothingToChange.onlySaysAlreadyDone(.cancelSessionEndRequest))
    }

    @Test func choosingTheCooldownInForceIsAlreadyDone() {
        #expect(PolicyError.nothingToChange.onlySaysAlreadyDone(.submit(change: .setEndEarlyWait(seconds: 600))))
        #expect(PolicyError.nothingToChange.onlySaysAlreadyDone(.submit(change: .setLooseningCooldown(seconds: 3_600))))
    }

    /// A double click on the shield's button or on the Limits row's.
    @Test func anOpenThatAlreadyRunsIsAlreadyDone() {
        #expect(PolicyError.openAlreadyRunning.onlySaysAlreadyDone(.startOpen(limitID: UUID())))
        #expect(!PolicyError.noOpensLeft.onlySaysAlreadyDone(.startOpen(limitID: UUID())))
    }

    @Test func anyOtherRefusalIsReported() {
        #expect(!PolicyError.nothingToChange.onlySaysAlreadyDone(.submit(change: .setAdultPreset(enabled: true))))
        #expect(!PolicyError.unknownPendingChange(id: UUID()).onlySaysAlreadyDone(.cancelSessionEndRequest))
        #expect(!PolicyError.sessionIsLocked.onlySaysAlreadyDone(.requestSessionEnd))
    }
}
