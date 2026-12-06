import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct ConsentActionTests {
    private func action(
        _ consent: AutomationConsent?, inFlight: Bool = false, held: Bool = false, blocked: Bool = false
    ) -> ConsentAction {
        ConsentAction(consent: consent, isInFlight: inFlight, isHeld: held, isAnythingBlocked: blocked)
    }

    @Test func anAnswerEitherWayIsRead() {
        #expect(action(.allowed) == .read)
        #expect(action(.denied) == .read)
        // A hold is about asking; an answered browser is read whatever onboarding does.
        #expect(action(.allowed, held: true) == .read)
        #expect(action(.denied, held: true) == .read)
    }

    @Test func nothingKnownIsCheckedNeverRead() {
        #expect(action(nil) == .check)
        #expect(action(.notRunning) == .check)
        #expect(action(.unknown(status: -50)) == .check)
        #expect(action(nil, held: true) == .check)
    }

    @Test func notAskedIsAskedOffTheReading() {
        #expect(action(.notAsked) == .ask)
        #expect(action(.notAsked, blocked: true) == .ask)
    }

    @Test func aHoldWaitsOnlyWhileNothingIsBlocked() {
        #expect(action(.notAsked, held: true) == .wait)
        #expect(action(.notAsked, held: true, blocked: true) == .ask)
    }

    @Test func aCheckOrQuestionOnItsWayIsWaitedFor() {
        #expect(action(nil, inFlight: true) == .wait)
        #expect(action(.notAsked, inFlight: true, blocked: true) == .wait)
        // An answer stands while it is checked again.
        #expect(action(.allowed, inFlight: true) == .read)
    }

    @Test func blocksAreEmptyOnlyWithNoRuleAndNoPreset() throws {
        #expect(ActiveBlocks(sources: [], includesAdultPreset: false).isEmpty)
        let reason = BlockReason.sessionSite(sessionID: UUID())
        #expect(ActiveBlocks(sources: [ActiveBlocks.Source(reason: reason, rules: [])], includesAdultPreset: false).isEmpty)
        #expect(!ActiveBlocks(sources: [], includesAdultPreset: true).isEmpty)
        let source = ActiveBlocks.Source(reason: reason, rules: [try Fixture.rule("example.org")])
        #expect(!ActiveBlocks(sources: [source], includesAdultPreset: false).isEmpty)
    }
}
