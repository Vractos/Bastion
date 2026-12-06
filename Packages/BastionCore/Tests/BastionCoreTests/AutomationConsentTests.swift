import BastionCore
import Testing

@Suite struct AutomationConsentTests {
    @Test func theStatusesMacOSAnswersWithAreNamed() {
        #expect(AutomationConsent(status: 0) == .allowed)
        #expect(AutomationConsent(status: -1744) == .notAsked)
        #expect(AutomationConsent(status: -1743) == .denied)
        #expect(AutomationConsent(status: -600) == .notRunning)
        #expect(AutomationConsent(status: -50) == .unknown(status: -50))
    }

    @Test func onlyAnAnswerEitherWayCountsAsAnswered() {
        #expect(AutomationConsent.allowed.isAnswered)
        #expect(AutomationConsent.denied.isAnswered)
        #expect(!AutomationConsent.notAsked.isAnswered)
        #expect(!AutomationConsent.notRunning.isAnswered)
        #expect(!AutomationConsent.unknown(status: -50).isAnswered)
    }
}
