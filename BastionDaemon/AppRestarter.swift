import BastionEngine
import Foundation
import OSLog
import SystemConfiguration

/// Brings the app back when it has gone silent: quit, killed, unloaded from launchd, or
/// stopped with `kill -STOP`. Also starts the new app after an update (`DaemonUpdater`).
enum AppRestarter {
    private static let launchctl = URL(filePath: "/bin/launchctl")

    /// - Parameter reason: for the log, such as "the app has gone silent".
    static func restart(_ agent: AppAgent, because reason: String, logger: Logger) async {
        guard FileManager.default.fileExists(atPath: agent.jobFile.path) else {
            // Not installed as a launch agent (a development run without one): nothing to do.
            return
        }
        guard let userID = consoleUserID() else {
            // Nobody is logged in at the screen, so there is no session to run the app in.
            return
        }
        let domain = "gui/\(userID)"
        let service = "\(domain)/\(agent.label)"
        logger.notice("Restarting \(service, privacy: .public): \(reason, privacy: .public).")

        // Gotcha: `launchctl disable` survives a bootout and makes bootstrap fail, so the
        // job is enabled first, whatever state it is in.
        await run(["enable", service], logger: logger)
        if await run(["print", service], logger: nil) == 0 {
            // Loaded: kill and start again. Gotcha: a plain start would do nothing for a
            // process that is still there but stopped.
            await run(["kickstart", "-k", service], logger: logger)
        } else {
            await run(["bootstrap", domain, agent.jobFile.path], logger: logger)
        }
    }

    /// The user sitting at the screen, or `nil` at the login window and before anyone logs in.
    static func consoleUserID() -> uid_t? {
        var userID: uid_t = 0
        guard let name = SCDynamicStoreCopyConsoleUser(nil, &userID, nil) as String?, name != "loginwindow" else {
            return nil
        }
        return userID
    }

    /// Runs `launchctl` with its output silenced and returns its exit status; `nil` if it
    /// could not be started. A failure is logged unless `logger` is `nil` (for a call that is
    /// only a question).
    @discardableResult
    private static func run(_ arguments: [String], logger: Logger?) async -> Int32? {
        await ToolRunner.run(launchctl, arguments: arguments, logsArguments: true, silencesOutput: true, logger: logger)
    }
}
