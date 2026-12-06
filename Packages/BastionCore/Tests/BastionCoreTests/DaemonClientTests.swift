import BastionCore
import Foundation
import Testing

/// How the app's client copes with a daemon that is slow, stuck or gone. The happy path over
/// a real coordinator is in `DaemonXPCListenerTests`.
@Suite struct DaemonClientTests {
    @Test func returnsAnAnswerThatArrivesInTime() async throws {
        let daemon = StubDaemon(.answers(after: 0))
        defer { daemon.invalidate() }
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)

        #expect(try await client.send(.status) == StubDaemon.reply)
    }

    @Test func numbersTheRequestsInTheOrderTheyWereSent() async throws {
        let daemon = StubDaemon(.answers(after: 0))
        defer { daemon.invalidate() }
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)

        let first = try await client.sendNumbered(.status)
        let second = try await client.sendNumbered(.status)
        #expect(first.reply == StubDaemon.reply)
        #expect(second.requestNumber > first.requestNumber)
    }

    /// Gotcha: the only test here that measures time. The bound is twenty times the time
    /// limit, so only a time limit that does not work at all can fail it.
    @Test func givesUpOnADaemonThatNeverAnswers() async throws {
        let daemon = StubDaemon(.neverAnswers)
        defer { daemon.invalidate() }
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)
        let start = ContinuousClock.now

        await #expect(throws: DaemonClientError.timedOut) {
            try await client.send(.status, timeout: .milliseconds(100))
        }
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    /// Gotcha: runs on real time, with wide gaps on purpose: the answer comes six times the
    /// time limit late, and the test waits twice as long again for it. On a loaded machine
    /// the answer can only come later, which still tests the same thing.
    @Test func dropsAnAnswerThatArrivesAfterTheTimeLimit() async throws {
        let daemon = StubDaemon(.answers(after: 0.3))
        defer { daemon.invalidate() }
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)

        await #expect(throws: DaemonClientError.timedOut) {
            try await client.send(.status, timeout: .milliseconds(50))
        }
        // The late answer arrives while this waits. Resuming the request a second time would
        // stop the test process, so getting past here is the check.
        try await Task.sleep(for: .milliseconds(600))
        #expect(try await client.send(.status, timeout: .seconds(5)) == StubDaemon.reply)
    }

    @Test func keepsFailingOnceTheConnectionWasClosed() async throws {
        let daemon = StubDaemon(.hangsUp)
        defer { daemon.invalidate() }
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)

        for _ in 1...2 {
            do {
                _ = try await client.send(.status, timeout: .seconds(5))
                Issue.record("expected the request to fail")
            } catch {
                #expect(error.callsForNewConnection)
                #expect(error != .timedOut)
            }
        }
    }

    @Test func failsAtOnceOnceTheDaemonWentAway() async throws {
        // Invalidating the listener invalidates the connections made from its endpoint, as
        // the daemon being replaced does. Until the client's invalidation handler has run, a
        // request still goes out and fails with XPC's own error; after, it fails at once
        // with the client's "closed" message, which is what this waits for.
        //
        // Gotcha: the invalidation reaches the open connection asynchronously. On a slower
        // machine (CI) a request sent right after `invalidate()` can still be answered, so an
        // answer here only means "not closed yet". A client that never closes still fails:
        // the loop ends without the "closed" error.
        let daemon = StubDaemon(.answers(after: 0))
        let client = DaemonClient(listenerEndpoint: daemon.endpoint)
        #expect(try await client.send(.status) == StubDaemon.reply)
        daemon.invalidate()

        let closed = DaemonClientError.connectionFailed(DaemonClient.closedMessage)
        var lastError: DaemonClientError?
        for _ in 0..<500 where lastError != closed {
            do {
                _ = try await client.send(.status, timeout: .seconds(5))
            } catch {
                lastError = error
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(lastError == closed, "\(String(describing: lastError))")
    }

    @Test func onlyADoubtfulConnectionCallsForANewOne() {
        #expect(DaemonClientError.connectionFailed("gone").callsForNewConnection)
        #expect(DaemonClientError.timedOut.callsForNewConnection)
        #expect(!DaemonClientError.undecodable(reason: "answer: missing key").callsForNewConnection)
    }
}
