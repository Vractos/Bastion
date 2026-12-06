import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// A coordinator wired to a scratch folder: its own hosts file, state directory and clock.
/// Making a second coordinator from the same harness simulates the daemon restarting.
struct CoordinatorHarness {
    static let originalHosts = "127.0.0.1\tlocalhost\n"

    let directory: TemporaryDirectory
    let clock = ManualClockSource()
    let problems = Recorder<CoordinatorProblem>()
    let hostsFileChanges = Recorder<Bool>()
    let appRestarts = Recorder<Bool>()
    let updatesStarted = Recorder<AppVersion>()

    init() throws {
        directory = try TemporaryDirectory()
        try writeHosts(Self.originalHosts)
    }

    var hostsFile: URL { directory.file("hosts") }
    var stateDirectory: URL { directory.file("state") }
    var stateFile: URL { directory.file("state/state.json") }
    var backupFile: URL { directory.file("state/state.backup.json") }

    // MARK: - Coordinators

    /// A coordinator that has not been started yet.
    func makeIdleCoordinator(
        adultPresetNames: [Domain] = [], installedVersion: AppVersion? = nil
    ) throws -> BlockingCoordinator {
        try BlockingCoordinator(
            clock: clock,
            store: StateStore(directory: stateDirectory),
            hostsFile: HostsFileEnforcer(fileURL: hostsFile),
            adultPresetNames: adultPresetNames,
            report: { [problems] in problems.record($0) },
            hostsFileDidChange: { [hostsFileChanges] in hostsFileChanges.record(true) },
            restartApp: { [appRestarts] in appRestarts.record(true) },
            installedVersion: installedVersion,
            startUpdate: { [updatesStarted] in updatesStarted.record($0) }
        )
    }

    /// A started coordinator.
    func makeCoordinator(
        adultPresetNames: [Domain] = [], installedVersion: AppVersion? = nil
    ) async throws -> BlockingCoordinator {
        let coordinator = try makeIdleCoordinator(
            adultPresetNames: adultPresetNames, installedVersion: installedVersion
        )
        await coordinator.start()
        return coordinator
    }

    /// Ticks the coordinator as the daemon's timer does, one second apart.
    func tick(_ coordinator: BlockingCoordinator, times: Int = 1) async {
        for _ in 0..<times {
            clock.pass(1)
            await coordinator.tick()
        }
    }

    // MARK: - Requests

    struct UnexpectedReply: Error {
        let request: DaemonRequest
        let reply: DaemonReply
    }

    /// Sends a request that is expected to succeed and returns the picture and the health.
    func exchange(
        _ request: DaemonRequest, with coordinator: BlockingCoordinator
    ) async throws -> (snapshot: StatusSnapshot, health: DaemonHealth) {
        let reply = await coordinator.handle(request)
        guard case .status(let snapshot, let health) = reply else {
            throw UnexpectedReply(request: request, reply: reply)
        }
        return (snapshot, health)
    }

    /// Sends a request that is expected to succeed and returns the resulting picture.
    @discardableResult
    func send(_ request: DaemonRequest, to coordinator: BlockingCoordinator) async throws -> StatusSnapshot {
        try await exchange(request, with: coordinator).snapshot
    }

    /// Creates a list with the given sites and returns its ID.
    func addList(_ name: String, sites: String..., to coordinator: BlockingCoordinator) async throws -> UUID {
        let snapshot = try await send(.submit(change: .addList(name: name)), to: coordinator)
        let listID = try #require(snapshot.lists.last?.id)
        for site in sites {
            try await send(
                .submit(change: .addRule(rule: try Fixture.rule(site), to: .list(listID: listID))), to: coordinator
            )
        }
        return listID
    }

    /// Creates a daily limit on one site and returns its ID.
    func addLimit(
        _ name: String, site: String, minutes: Int, to coordinator: BlockingCoordinator
    ) async throws -> UUID {
        let definition = try Fixture.limit(name, site: site, minutes: minutes)
        let snapshot = try await send(.submit(change: .addLimit(definition: definition)), to: coordinator)
        return try #require(snapshot.limits.last?.id)
    }

    /// The app at work for `seconds`: after one report right now, the daemon ticks and the
    /// app reports once a second that these limits are in use. Returns the last picture.
    @discardableResult
    func use(
        _ limitIDs: Set<UUID> = [], for seconds: Int, with coordinator: BlockingCoordinator
    ) async throws -> StatusSnapshot {
        var snapshot = try await send(.reportUsage(limitIDs: limitIDs, measurement: .measuring), to: coordinator)
        for _ in 0..<seconds {
            clock.pass(1)
            snapshot = try await send(.reportUsage(limitIDs: limitIDs, measurement: .measuring), to: coordinator)
            await coordinator.tick()
        }
        return snapshot
    }

    func isUnavailable(_ coordinator: BlockingCoordinator) async -> Bool {
        if case .unavailable = await coordinator.handle(.status) { true } else { false }
    }

    // MARK: - Files

    func writeHosts(_ text: String) throws {
        try Data(text.utf8).write(to: hostsFile)
    }

    func hostsText() throws -> String {
        try String(contentsOf: hostsFile, encoding: .utf8)
    }

    /// The blocked names currently in the hosts file, IPv4 lines only.
    func blockedNamesInHostsFile() throws -> [String] {
        try hostsText().split(separator: "\n").compactMap { line in
            line.hasPrefix("0.0.0.0 ") ? String(line.dropFirst("0.0.0.0 ".count)) : nil
        }
    }

    func damageBothStateFiles() throws {
        for file in [stateFile, backupFile] {
            try Data("damaged".utf8).write(to: file)
        }
    }

    /// Makes saving fail by putting a plain file where the state directory belongs.
    /// (Making the directory read-only would not do: the store resets its permissions.)
    func blockSaving() throws {
        try FileManager.default.moveItem(at: stateDirectory, to: directory.file("state-moved-aside"))
        try Data().write(to: stateDirectory)
    }

    func unblockSaving() throws {
        try FileManager.default.removeItem(at: stateDirectory)
    }

    // MARK: - Problems

    func reported(_ matches: (CoordinatorProblem) -> Bool) -> [CoordinatorProblem] {
        problems.values.filter(matches)
    }
}
