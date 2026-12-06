import BastionCore
import Testing

@Suite struct ConsentWaitTests {
    private func wait(_ consent: AutomationConsent?, asking: Bool = false, held: Bool = false) -> ConsentWait {
        ConsentWait(consent: consent, isAsking: asking, isHeld: held)
    }

    @Test func aQuestionOnItsWayComesFirst() {
        #expect(wait(nil, asking: true) == .asking)
        #expect(wait(.notAsked, asking: true, held: true) == .asking)
        #expect(wait(.unknown(status: -50), asking: true) == .asking)
    }

    @Test func aHoldExplainsOnlyABrowserNotAskedYet() {
        #expect(wait(.notAsked, held: true) == .held)
        #expect(wait(nil, held: true) == .unanswered(status: nil))
        #expect(wait(.unknown(status: -50), held: true) == .unanswered(status: -50))
    }

    @Test func anythingElseIsUnansweredNeverSilent() {
        #expect(wait(nil) == .unanswered(status: nil))
        #expect(wait(.notRunning) == .unanswered(status: nil))
        #expect(wait(.notAsked) == .unanswered(status: nil))
        #expect(wait(.unknown(status: -50)) == .unanswered(status: -50))
    }
}
