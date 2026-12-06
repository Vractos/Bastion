import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// How the coordinator answers a request to install an update, and how the update's progress
/// reaches the status. The update itself runs elsewhere (`UpdateInstallerTests`).
@Suite struct UpdateRequestTests {
    private let installed: AppVersion
    private let offered: AppVersion

    init() throws {
        installed = try ReleaseFixture.version("0.1.0")
        offered = try ReleaseFixture.version("0.2.0")
    }

    @Test func aStatusShowsNoUpdateUntilOneIsAskedFor() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: installed)
        #expect(try await harness.send(.status, to: coordinator).update == .idle)
    }

    @Test func aNewerVersionStartsAnUpdateOnce() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: installed)
        let snapshot = try await harness.send(.installUpdate(version: offered), to: coordinator)
        #expect(snapshot.update == .downloading(version: offered))
        #expect(harness.updatesStarted.values == [offered])

        // A second request while it runs, even for another version, starts nothing.
        let newer = try ReleaseFixture.version("0.3.0")
        let again = try await harness.send(.installUpdate(version: newer), to: coordinator)
        #expect(again.update == .downloading(version: offered))
        #expect(harness.updatesStarted.values == [offered])
    }

    @Test func theUpdatesProgressReachesEveryLaterStatus() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: installed)
        try await harness.send(.installUpdate(version: offered), to: coordinator)
        await coordinator.updateProgressed(.installing(version: offered))
        #expect(try await harness.send(.status, to: coordinator).update == .installing(version: offered))
        await coordinator.updateProgressed(.failed(version: offered, reason: .signatureCheckFailed))
        let failed = try await harness.send(.reportUsage(limitIDs: [], measurement: .measuring), to: coordinator)
        #expect(failed.update == .failed(version: offered, reason: .signatureCheckFailed))

        // After a failure the person can try again.
        let retried = try await harness.send(.installUpdate(version: offered), to: coordinator)
        #expect(retried.update == .downloading(version: offered))
        #expect(harness.updatesStarted.values == [offered, offered])
    }

    @Test func noDowngradeAndNoReinstall() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: offered)
        for requested in [installed, offered] {
            let snapshot = try await harness.send(.installUpdate(version: requested), to: coordinator)
            #expect(snapshot.update == .failed(version: requested, reason: .notNewer))
        }
        #expect(harness.updatesStarted.values.isEmpty)
    }

    @Test func aDaemonWithoutAKnownVersionStartsNothing() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: nil)
        let snapshot = try await harness.send(.installUpdate(version: offered), to: coordinator)
        #expect(snapshot.update == .failed(version: offered, reason: .installedVersionUnknown))
        #expect(harness.updatesStarted.values.isEmpty)
    }

    @Test func anUpdateRequestChangesNothingInTheState() async throws {
        let harness = try CoordinatorHarness()
        let coordinator = try await harness.makeCoordinator(installedVersion: installed)
        _ = try await harness.addList("Social", sites: "x.com", "reddit.com", to: coordinator)
        let hostsBefore = try harness.hostsText()
        let before = try await harness.send(.status, to: coordinator)
        let after = try await harness.send(.installUpdate(version: offered), to: coordinator)
        #expect(after.withUpdate(.idle) == before.withUpdate(.idle))
        #expect(try harness.hostsText() == hostsBefore)
    }

    @Test func aDaemonHoldingItsBlocksStartsNoUpdate() async throws {
        let harness = try CoordinatorHarness()
        let first = try await harness.makeCoordinator(installedVersion: installed)
        try await harness.send(.submit(change: .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList)), to: first)
        try harness.damageBothStateFiles()
        let holding = try await harness.makeCoordinator(installedVersion: installed)
        guard case .unavailable = await holding.handle(.installUpdate(version: offered)) else {
            Issue.record("expected the request to be refused while holding")
            return
        }
        #expect(harness.updatesStarted.values.isEmpty)
    }
}
