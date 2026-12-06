import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The real XPC path, end to end inside the test process: an anonymous listener stands in for
/// the daemon's Mach service, and the app's own `DaemonClient` talks to it.
@Suite struct DaemonXPCListenerTests {
    private let harness: CoordinatorHarness

    init() throws {
        harness = try CoordinatorHarness()
    }

    private func makeListener(clientCodeSigningRequirement: String?) async throws -> DaemonXPCListener {
        let listener = DaemonXPCListener(
            listener: .anonymous(),
            service: DaemonXPCService(coordinator: try await harness.makeCoordinator()),
            optionalClientCodeSigningRequirement: clientCodeSigningRequirement
        )
        listener.resume()
        return listener
    }

    @Test func theAppsClientTalksToTheDaemonOverXPC() async throws {
        let listener = try await makeListener(clientCodeSigningRequirement: nil)
        defer { listener.invalidate() }
        let client = DaemonClient(listenerEndpoint: listener.endpoint)

        let rule = try Fixture.rule("x.com")
        guard case .status(let snapshot, let health) = try await client.send(
            .submit(change: .addRule(rule: rule, to: .alwaysOnList))
        ) else {
            Issue.record("expected a status reply")
            return
        }
        #expect(snapshot.alwaysOnRules == [rule])
        #expect(health == .healthy)
        #expect(try await client.send(.requestSessionEnd) == .refused(error: .noSessionRunning))
        #expect(try harness.blockedNamesInHostsFile() == ["www.x.com", "x.com"])
    }

    @Test func aProcessThatIsNotOurSignedAppIsTurnedAway() async throws {
        // The test runner is not signed as com.vinicius.Bastion, so the real requirement must
        // reject it before the request reaches the coordinator.
        let listener = try await makeListener(clientCodeSigningRequirement: DaemonService.clientCodeSigningRequirement)
        defer { listener.invalidate() }
        let client = DaemonClient(listenerEndpoint: listener.endpoint)

        await #expect(throws: DaemonClientError.self) {
            try await client.send(.submit(change: .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList)))
        }
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func theClientRefusesAnAnswererThatIsNotOurSignedDaemon() async throws {
        // The mirror case: the app must not accept answers from an impostor service.
        let listener = try await makeListener(clientCodeSigningRequirement: nil)
        defer { listener.invalidate() }
        let client = DaemonClient(
            listenerEndpoint: listener.endpoint, codeSigningRequirement: DaemonService.daemonCodeSigningRequirement
        )
        await #expect(throws: DaemonClientError.self) { try await client.send(.status) }
    }
    // MARK: - The app leaving

    private func limitedCoordinator() async throws -> (DaemonXPCListener, BlockingCoordinator) {
        let coordinator = try await harness.makeCoordinator()
        harness.clock.pass(until: .monday, 12)
        _ = try await harness.addLimit("Reddit", site: "reddit.com", minutes: 30, to: coordinator)
        let listener = DaemonXPCListener(
            listener: .anonymous(), service: DaemonXPCService(coordinator: coordinator),
            optionalClientCodeSigningRequirement: nil
        )
        listener.resume()
        return (listener, coordinator)
    }

    /// Waits until the hosts file blocks reddit.com, or gives up after two seconds.
    private func waitForTheBlock() async throws -> Bool {
        for _ in 0..<200 {
            if try harness.blockedNamesInHostsFile() == ["reddit.com", "www.reddit.com"] {
                return true
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test func anAppWhoseConnectionEndsWhileMeasuringBlocksLimitedSitesAtOnce() async throws {
        let (listener, _) = try await limitedCoordinator()
        defer { listener.invalidate() }
        var client: DaemonClient? = DaemonClient(listenerEndpoint: listener.endpoint)
        _ = try await client?.send(.reportUsage(limitIDs: [], measurement: .measuring))
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)

        // Letting the client go closes its connection, as the app's quitting does.
        client = nil
        #expect(try await waitForTheBlock(), "blocked well within the ten seconds of allowance")
    }

    @Test func anAppWhoseConnectionEndsWhileNotMeasuringChangesNothing() async throws {
        // Another login session's copy reports "interrupted"; its leaving is no news.
        let (listener, coordinator) = try await limitedCoordinator()
        defer { listener.invalidate() }
        try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        var client: DaemonClient? = DaemonClient(listenerEndpoint: listener.endpoint)
        _ = try await client?.send(.reportUsage(limitIDs: [], measurement: .interrupted))
        #expect(await coordinator.reportingClientCount == 1)
        client = nil

        // Waits for the sign that the daemon has handled the leaving, not for a block that
        // might only come later.
        var waits = 0
        while await coordinator.reportingClientCount > 0, waits < 500 {
            try await Task.sleep(for: .milliseconds(10))
            waits += 1
        }
        #expect(await coordinator.reportingClientCount == 0, "the leaving reached the coordinator")
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
        #expect(try await harness.send(.status, to: coordinator).isUsageMeasured)
    }
}
