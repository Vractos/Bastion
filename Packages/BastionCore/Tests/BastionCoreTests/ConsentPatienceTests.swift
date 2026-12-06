import BastionCore
import Testing

@Suite struct ConsentPatienceTests {
    private let start = SuspendingClock.now
    private let length = ConsentPatience.length

    @Test func runsOutOnlyAfterItsLength() {
        var patience = ConsentPatience()
        let answers = [start, start + length - .milliseconds(1), start + length, start + length * 10].map {
            patience.hasRunOut(for: "Dia", now: $0)
        }
        #expect(answers == [false, false, true, true])
    }

    @Test func aResetStartsTheWaitAfresh() {
        var patience = ConsentPatience()
        _ = patience.hasRunOut(for: "Dia", now: start)
        patience.reset(for: "Dia")
        let answers = [start + length, start + length * 2].map { patience.hasRunOut(for: "Dia", now: $0) }
        #expect(answers == [false, true])
    }

    @Test func eachBrowserWaitsOnItsOwn() {
        var patience = ConsentPatience()
        _ = patience.hasRunOut(for: "Dia", now: start)
        let hasSafariRunOut = patience.hasRunOut(for: "Safari", now: start + length)
        patience.reset(for: "Safari")
        let hasDiaRunOut = patience.hasRunOut(for: "Dia", now: start + length)
        #expect(!hasSafariRunOut)
        #expect(hasDiaRunOut)
    }
}
