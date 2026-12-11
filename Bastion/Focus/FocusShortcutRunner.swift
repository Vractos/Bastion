import BastionCore
import Foundation
import OSLog

/// Runs the helper shortcut that turns a macOS Focus on or off (`FocusAction`), with
/// `/usr/bin/shortcuts`. There is no public API for an app to set a Focus; Raycast and others
/// use a shortcut the same way.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default,
/// and a shortcut can take seconds.
nonisolated enum FocusShortcutRunner {
    /// The shortcut's name. Settings tells the person to make it under this name.
    static let shortcutName = "Bastion Focus"
    /// A shortcut still running after this long is stopped and counts as failed.
    static let timeout: Duration = .seconds(10)

    private static let tool = URL(filePath: "/usr/bin/shortcuts")

    /// Whether a shortcut with `shortcutName` exists.
    @concurrent static func isInstalled() async -> Bool {
        guard let output = await run(["list"]) else {
            return false
        }
        return output.split(separator: "\n").contains { $0 == shortcutName }
    }

    /// Runs the shortcut with the action's input; `true` when it finished in time.
    @concurrent static func perform(_ action: FocusAction) async -> Bool {
        let input = FileManager.default.temporaryDirectory.appending(path: "bastion-focus-\(UUID().uuidString).txt")
        do {
            try Data(action.shortcutInput.utf8).write(to: input)
        } catch {
            AppLog.focus.error("Could not write the Focus shortcut's input: \(error.localizedDescription, privacy: .public)")
            return false
        }
        defer { try? FileManager.default.removeItem(at: input) }
        return await run(["run", shortcutName, "--input-path", input.path]) != nil
    }

    /// Runs the tool and returns what it printed, or `nil` when it failed or timed out
    /// (logged).
    private static func run(_ arguments: [String]) async -> String? {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = AsyncStream<Void> { continuation in
            process.terminationHandler = { _ in continuation.finish() }
        }
        do {
            try process.run()
        } catch {
            AppLog.focus.error("Could not start shortcuts: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            process.terminate()
        }
        // Gotcha: read while it runs. A full pipe would keep the tool from exiting.
        var data = Data()
        do {
            for try await byte in output.fileHandleForReading.bytes {
                data.append(byte)
            }
        } catch {
            AppLog.focus.error("Could not read shortcuts' output: \(error.localizedDescription, privacy: .public)")
        }
        for await _ in finished {}
        watchdog.cancel()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            AppLog.focus.error(
                "shortcuts \(arguments.first ?? "", privacy: .public) failed with status \(process.terminationStatus)"
            )
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }
}
