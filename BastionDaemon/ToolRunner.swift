import Foundation
import OSLog

/// Runs a command-line tool to the end, for the daemon's calls into the system
/// (`launchctl`, `dscacheutil`, `killall`).
enum ToolRunner {
    /// How long a tool may run before it is stopped. Each one normally takes milliseconds.
    ///
    /// Gotcha: without a limit, one tool that hangs would hold its caller for good. For the
    /// DNS flushes that means no flush ever again (`DNSFlushQueue` waits for the one in
    /// progress), with nothing in the log to say why.
    static let defaultTimeLimit = Duration.seconds(10)

    /// How a run ended.
    private enum Outcome: Sendable {
        case notStarted(String)
        case finished(Process.TerminationReason, status: Int32)
    }

    /// Runs `executable` with `arguments`, waits for it without holding a thread, and returns
    /// its exit status; `nil` if it could not be started or did not exit by itself (a
    /// signal, including the one sent when it ran out of time). Every outcome but a zero
    /// exit is logged unless `logger` is `nil` (for a call that is only a question).
    ///
    /// - Parameters:
    ///   - logsArguments: whether the log names the arguments as well as the tool.
    ///   - silencesOutput: sends the tool's output and errors nowhere instead of to the
    ///     daemon's own.
    ///   - timeLimit: how long the tool may run; only a tool that has real work to do (such as
    ///     unpacking an update) gets more than `defaultTimeLimit`.
    @discardableResult
    static func run(
        _ executable: URL,
        arguments: [String],
        logsArguments: Bool = false,
        silencesOutput: Bool = false,
        timeLimit: Duration = defaultTimeLimit,
        logger: Logger?
    ) async -> Int32? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if silencesOutput {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
        }
        let name = executable.lastPathComponent
        let command = logsArguments ? "\(name) \(arguments.joined(separator: " "))" : name

        var deadline: Task<Void, Never>?
        // Gotcha: the termination handler is set before `run()`, so it cannot miss an exit,
        // and it is the only thing that resumes once the tool started. If `run()` throws,
        // there is no process and the handler never fires, so the failure resumes instead.
        let outcome: Outcome = await withCheckedContinuation { continuation in
            process.terminationHandler = { finished in
                let outcome = Outcome.finished(finished.terminationReason, status: finished.terminationStatus)
                continuation.resume(returning: outcome)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: .notStarted(String(describing: error)))
                return
            }
            deadline = stop(process, after: timeLimit, command: command, logger: logger)
        }
        deadline?.cancel()
        return result(of: outcome, command: command, logger: logger)
    }

    /// Stops the tool once its time is up, unless cancelled first because it finished.
    ///
    /// Gotcha: `terminate()` sends SIGTERM, and the termination handler then fires as for any
    /// other end, so the waiting caller is resumed exactly once either way.
    ///
    /// Gotcha: the daemon ignores SIGTERM itself (`BastionDaemon`), and an ignored signal is
    /// normally inherited by a child. `Process` resets signal handling in the child, so the
    /// tool can still be stopped this way.
    private static func stop(
        _ process: Process, after timeLimit: Duration, command: String, logger: Logger?
    ) -> Task<Void, Never> {
        Task {
            do {
                try await Task.sleep(for: timeLimit)
            } catch {
                // Cancelled: the tool finished in time.
                return
            }
            logger?.error(
                "\(command, privacy: .public) did not finish within \(timeLimit, privacy: .public); stopping it."
            )
            process.terminate()
        }
    }

    private static func result(of outcome: Outcome, command: String, logger: Logger?) -> Int32? {
        switch outcome {
        case .notStarted(let problem):
            logger?.error("Could not run \(command, privacy: .public): \(problem, privacy: .public)")
            return nil
        case .finished(.exit, let status):
            if status != 0 {
                logger?.error("\(command, privacy: .public) exited with \(status, privacy: .public)")
            }
            return status
        case .finished(.uncaughtSignal, let signal):
            logger?.error("\(command, privacy: .public) was ended by signal \(signal, privacy: .public)")
            return nil
        case .finished(let reason, _):
            // A termination reason added to Foundation later.
            logger?.error("\(command, privacy: .public) ended with reason \(reason.rawValue, privacy: .public)")
            return nil
        }
    }
}
