import BastionCore
import BastionWording
import Foundation
import Testing

/// What a refusal from the daemon says.
@Suite struct PolicyErrorMessageTests {
    @Test func theNameCapIsTheDaemons() {
        #expect(PolicyError.invalidName.message
            == "A name is needed, up to \(PolicyLimits.maximumNameBytes) characters. "
            + "Accented letters and emoji count as more than one.")
    }

    @Test func theBoundsOfALimitAreTheDaemons() {
        #expect(PolicyError.invalidLimit.message == "A daily limit needs between 1 minute and 24 hours a day.")
    }

    @Test func refusalsAboutThingsThatAreGone() {
        #expect(PolicyError.unknownList(listID: UUID()).message == "That list no longer exists.")
        #expect(PolicyError.unknownSchedule(scheduleID: UUID()).message == "That schedule no longer exists.")
        #expect(PolicyError.unknownLimit(limitID: UUID()).message == "That limit no longer exists.")
        #expect(PolicyError.unknownPendingChange(id: UUID()).message == "That change is no longer waiting.")
    }

    @Test func refusalsAboutOpens() {
        #expect(PolicyError.notAnOpensLimit(limitID: UUID()).message == "That limit counts time, not opens.")
        #expect(PolicyError.noOpensLeft.message == "All of today’s opens are used. They come back at midnight.")
        #expect(PolicyError.openAlreadyRunning.message == "An open is already running.")
        #expect(PolicyError.waitingForGap.message
            == "The next open can’t start yet: the gap after the last one is still running.")
        #expect(PolicyError.blockedForAnotherReason.message
            == "Something else blocks these sites right now, so an open would not unblock them.")
    }

    @Test func refusalsAboutSessions() {
        #expect(PolicyError.sessionIsLocked.message == "This session is locked. It ends when its timer runs out.")
        #expect(PolicyError.noListsSelected.message == "Choose at least one list or site to block.")
        #expect(PolicyError.limitReached.message == "There is no room for more of these. Remove one first.")
    }
}
