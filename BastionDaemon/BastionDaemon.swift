import BastionCore
import BastionEngine
import Foundation
import OSLog

/// The root daemon's entry point. Everything that decides anything lives in `BastionEngine`;
/// this target only supplies the real clock, the real paths, logging and the Mach service.
@main
enum BastionDaemon {
    /// The development folder override exists in Debug builds only; the installed (Release)
    /// daemon has no such code path.
    #if DEBUG
        private static let allowsDevelopmentOverride = true
    #else
        private static let allowsDevelopmentOverride = false
    #endif

    static func main() async {
        let logger = Logger(subsystem: DaemonService.machServiceName, category: "daemon")
        #if DEBUG
            if let status = await UpdateRehearsal.runIfAsked(arguments: CommandLine.arguments, logger: logger) {
                exit(status)
            }
        #endif
        let coordinator: BlockingCoordinator
        let environment: DaemonEnvironment
        let updater: DaemonUpdater?
        do {
            environment = try DaemonEnvironment.resolve(
                variables: ProcessInfo.processInfo.environment,
                userID: getuid(),
                effectiveUserID: geteuid(),
                allowsDevelopmentOverride: allowsDevelopmentOverride
            )
            updater = makeUpdater(for: environment, logger: logger)
            coordinator = try makeCoordinator(in: environment, updater: updater, logger: logger)
        } catch {
            logger.fault("Cannot start: \(String(describing: error), privacy: .public)")
            exit(EXIT_FAILURE)
        }

        await coordinator.start()
        logger.notice("Running. Hosts file: \(environment.hostsFile.path, privacy: .public)")

        let ticking = Task { await tickForever(coordinator) }
        // An installed update ends the daemon like a planned stop, so launchd starts the new one.
        await updater?.connect(to: coordinator, stopDaemon: { ticking.cancel() })
        let listener = makeListener(for: coordinator, on: environment.machServiceName, logger: logger)
        listener.resume()
        let termination = stopOnTermination(ticking)
        await ticking.value

        // A planned stop (launchd unloading the job, an upgrade, a shutdown, an update just
        // installed): the regular save may be up to a minute old, and with it the usage
        // counted since.
        await coordinator.saveNow()
        // Gotcha: the listener stops serving when it is released, and nothing above uses it
        // after `resume()`; the same goes for the signal source. This keeps both alive until
        // the tick loop has ended.
        withExtendedLifetime((listener, termination)) {}
        logger.notice("Stopping.")
    }

    /// Ends the tick loop when launchd asks the daemon to stop.
    ///
    /// Gotcha: SIGTERM is ignored first, or its default action would end the process at
    /// once and nothing after the tick loop would run. The dispatch source still hears it.
    /// launchd sends SIGKILL only if the daemon has not exited some seconds later (its
    /// `ExitTimeOut`), and the one save left to do takes milliseconds.
    private static func stopOnTermination(_ ticking: Task<Void, Never>) -> any DispatchSourceSignal {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: DispatchQueue(label: "termination"))
        source.setEventHandler {
            ticking.cancel()
        }
        source.resume()
        return source
    }

    /// This daemon's own version, from the property list embedded in its binary.
    static func ownVersion() -> AppVersion? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        return AppVersion(text)
    }

    /// The updater of the installed daemon; `nil` for a development daemon, which has no
    /// installed copy to replace, and when the daemon cannot read its own version. Without
    /// one, every request to install an update is refused (`installedVersionUnknown`).
    private static func makeUpdater(for environment: DaemonEnvironment, logger: Logger) -> DaemonUpdater? {
        // Gotcha: `UpdateLayout.installed` holds the same paths as the installed environment
        // (`UpdateLayoutTests`), so only the installed daemon may use it.
        guard environment == .installed else {
            logger.notice("A development daemon installs no updates.")
            return nil
        }
        let layout = UpdateLayout.installed
        guard let version = ownVersion() else {
            logger.error("Cannot read this daemon's own version; updates are off.")
            return nil
        }
        let effects = SystemUpdateEffects(
            source: GitHubReleaseSource(),
            files: UpdateFiles(stagingDirectory: layout.stagingDirectory, handsFilesToRoot: true),
            logger: logger
        )
        return DaemonUpdater(
            installer: UpdateInstaller(effects: effects, layout: layout),
            installedVersion: version,
            installedApp: layout.installedApp,
            appAgent: environment.appAgent,
            logger: logger
        )
    }

    private static func makeCoordinator(
        in environment: DaemonEnvironment, updater: DaemonUpdater?, logger: Logger
    ) throws -> BlockingCoordinator {
        let flushes = DNSFlushQueue(logger: logger)
        return try BlockingCoordinator(
            clock: try SystemClockSource(),
            store: StateStore(directory: environment.stateDirectory),
            hostsFile: HostsFileEnforcer(fileURL: environment.hostsFile),
            adultPresetNames: adultPresetNames(in: environment, logger: logger),
            report: { DaemonLog.record($0, to: logger) },
            hostsFileDidChange: {
                guard environment.flushesDNSCache else {
                    return
                }
                // Flushing starts two short-lived processes; do it off the coordinator, one
                // at a time (`DNSFlushQueue`).
                Task { await flushes.flush() }
            },
            restartApp: {
                // Off the coordinator too: it waits for up to three runs of `launchctl`.
                Task { await AppRestarter.restart(environment.appAgent, because: "it has gone silent", logger: logger) }
            },
            installedVersion: updater == nil ? nil : ownVersion(),
            startUpdate: { version in
                // Off the coordinator and off the request queue: the update runs for minutes.
                Task { await updater?.start(version) }
            }
        )
    }

    /// The preset's sites, or none when the list is not installed. Without it the daemon
    /// still runs; it refuses to switch the preset on and says why.
    private static func adultPresetNames(in environment: DaemonEnvironment, logger: Logger) -> [Domain] {
        do {
            let names = PresetList.domains(in: try Data(contentsOf: environment.adultPresetFile))
            logger.notice("Adult content preset: \(names.count, privacy: .public) names.")
            return names
        } catch {
            logger.error("Adult content preset not loaded: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    private static func makeListener(
        for coordinator: BlockingCoordinator, on machServiceName: String, logger: Logger
    ) -> DaemonXPCListener {
        DaemonXPCListener(
            listener: NSXPCListener(machServiceName: machServiceName),
            service: DaemonXPCService(
                coordinator: coordinator,
                reportMalformedRequest: { DaemonLog.recordMalformedRequest(reason: $0, to: logger) }
            ),
            clientCodeSigningRequirement: DaemonService.clientCodeSigningRequirement
        )
    }

    /// Ticks once a second until the task is cancelled. Gotcha: the sleep also pauses while
    /// the Mac sleeps; the first tick after waking catches up, because timers are deadlines
    /// on the continuous clock, not counts of ticks.
    private static func tickForever(_ coordinator: BlockingCoordinator) async {
        while true {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            await coordinator.tick()
        }
    }
}
