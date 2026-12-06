import BastionCore
import BastionEngine
import Foundation
import OSLog

/// Runs the updates the coordinator admits (`DaemonRequest.installUpdate`), one at a time, off
/// the request queue: a download can take minutes, and every other request keeps being
/// answered meanwhile. Progress reaches the status through `BlockingCoordinator.updateProgressed`.
///
/// After a successful install it registers the new app with Launch Services, restarts the
/// app's launchd job and calls `stopDaemon`, which ends the daemon the way a planned stop
/// does (the state is saved). launchd (`KeepAlive`) then starts the new daemon.
actor DaemonUpdater {
    private let installer: UpdateInstaller
    private let installedVersion: AppVersion
    private let installedApp: URL
    private let appAgent: AppAgent
    private let logger: Logger
    private var coordinator: BlockingCoordinator?
    private var stopDaemon: @Sendable () -> Void = {}
    /// The update running now, or the last one. Each new one waits for it to end, so two never
    /// overlap, even for the moment between a failure being reported and its task ending.
    private var current: Task<Void, Never>?

    init(
        installer: UpdateInstaller, installedVersion: AppVersion, installedApp: URL, appAgent: AppAgent,
        logger: Logger
    ) {
        self.installer = installer
        self.installedVersion = installedVersion
        self.installedApp = installedApp
        self.appAgent = appAgent
        self.logger = logger
    }

    /// Call once, before the daemon serves requests.
    func connect(to coordinator: BlockingCoordinator, stopDaemon: @escaping @Sendable () -> Void) {
        self.coordinator = coordinator
        self.stopDaemon = stopDaemon
    }

    /// Starts installing `version` after any update still running. The coordinator has already
    /// admitted it (`UpdateAdmission`) and shows it as downloading.
    func start(_ version: AppVersion) {
        let previous = current
        current = Task {
            await previous?.value
            await run(version)
        }
    }

    private func run(_ version: AppVersion) async {
        guard let coordinator else {
            logger.fault("An update was asked for before the updater was connected.")
            return
        }
        logger.notice("Update to \(version, privacy: .public) started.")
        let logger = logger
        let outcome = await installer.install(
            version,
            over: installedVersion,
            report: { await coordinator.updateProgressed($0) },
            onStep: { DaemonLog.recordUpdateStep($0, version: version, to: logger) }
        )
        DaemonLog.recordUpdateOutcome(outcome, version: version, to: logger)
        guard case .installed = outcome else {
            return
        }
        // Gotcha: the app is restarted before the daemon stops. The new app then finds the old
        // daemon for a moment, or none, and its connection retries; the other way round, the
        // new daemon would keep talking to the old app until it went silent.
        await AppRegistration.refresh(installedApp, logger: logger)
        await AppRestarter.restart(appAgent, because: "an update was installed", logger: logger)
        stopDaemon()
    }
}
