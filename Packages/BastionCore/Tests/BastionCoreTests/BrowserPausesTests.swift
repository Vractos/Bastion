import BastionCore
import Testing

@Suite struct BrowserPausesTests {
    private let start = ContinuousClock.now
    private let slow = BrowserPauses.slowLookBudget + .milliseconds(1)

    /// Pauses with a first look already taken, so the next one is held to the budget.
    private func pausesAfterAFirstLook(at browser: String = "Dia") -> BrowserPauses {
        var pauses = BrowserPauses()
        _ = pauses.lookEnded(at: browser, took: .milliseconds(10), timedOut: false, now: start)
        return pauses
    }

    @Test func aFastLookLeavesTheBrowserAlone() {
        var pauses = pausesAfterAFirstLook()
        let reason = pauses.lookEnded(at: "Dia", took: .milliseconds(40), timedOut: false, now: start)
        #expect(reason == nil)
        #expect(!pauses.isPaused("Dia", at: start))
    }

    @Test func aLookOfExactlyTheBudgetIsNotSlow() {
        var pauses = pausesAfterAFirstLook()
        let reason = pauses.lookEnded(
            at: "Dia", took: BrowserPauses.slowLookBudget, timedOut: false, now: start
        )
        #expect(reason == nil)
    }

    @Test func aSlowLookPausesTheBrowserForAsLongAsATimeout() {
        var pauses = pausesAfterAFirstLook()
        let reason = pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start)
        #expect(reason == .slowLook(slow))
        #expect(pauses.isPaused("Dia", at: start))
        #expect(pauses.isPaused("Dia", at: start + BrowserPauses.length - .milliseconds(1)))
        #expect(!pauses.isPaused("Dia", at: start + BrowserPauses.length))
    }

    @Test func aTimeoutPausesTheBrowserEvenOnItsFirstLook() {
        var pauses = BrowserPauses()
        let reason = pauses.lookEnded(at: "Dia", took: .seconds(2), timedOut: true, now: start)
        #expect(reason == .timedOut)
        #expect(pauses.isPaused("Dia", at: start + .seconds(19)))
        #expect(!pauses.isPaused("Dia", at: start + .seconds(20)))
    }

    @Test func aTimeoutIsReportedAsSuchHoweverLongTheLookTook() {
        var pauses = pausesAfterAFirstLook()
        let reason = pauses.lookEnded(at: "Dia", took: .seconds(6), timedOut: true, now: start)
        #expect(reason == .timedOut)
    }

    @Test func theFirstLookIsNotHeldToTheBudget() {
        // It compiles the script and may wait for the Automation prompt.
        var pauses = BrowserPauses()
        #expect(pauses.lookEnded(at: "Dia", took: .seconds(5), timedOut: false, now: start) == nil)
        #expect(!pauses.isPaused("Dia", at: start))
        #expect(pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start) == .slowLook(slow))
    }

    @Test func aBrowserThatQuitIsForgottenAndItsNextLaunchStartsAfresh() {
        var pauses = pausesAfterAFirstLook()
        _ = pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start)
        pauses.forget("Dia")
        #expect(!pauses.isPaused("Dia", at: start))
        #expect(pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start) == nil)
    }

    @Test func eachBrowserIsPausedOnItsOwn() {
        var pauses = pausesAfterAFirstLook(at: "Dia")
        _ = pauses.lookEnded(at: "Safari", took: .milliseconds(10), timedOut: false, now: start)
        _ = pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start)
        #expect(pauses.isPaused("Dia", at: start))
        #expect(!pauses.isPaused("Safari", at: start))
        #expect(pauses.lookEnded(at: "Safari", took: .milliseconds(30), timedOut: false, now: start) == nil)
    }

    @Test func aLaterPauseStartsFromTheEndOfItsOwnLook() {
        var pauses = pausesAfterAFirstLook()
        _ = pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: start)
        let later = start + BrowserPauses.length + .seconds(1)
        #expect(!pauses.isPaused("Dia", at: later))
        _ = pauses.lookEnded(at: "Dia", took: slow, timedOut: false, now: later)
        #expect(pauses.isPaused("Dia", at: later + BrowserPauses.length - .milliseconds(1)))
    }
}
