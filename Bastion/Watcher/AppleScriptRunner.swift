import BastionCore
import Foundation

/// Runs AppleScript source and returns its text result.
///
/// Gotcha: `NSAppleScript` must be used on the main thread, and a script waits for the other
/// app to answer. Every script we send is therefore wrapped in a short `with timeout`, so a
/// browser that hangs can stall the app for a moment, not for the two-minute default. The
/// watcher then leaves that browser alone for a while (`BrowserPauses`), and does the same
/// with one that answers every request in time but slowly.
enum AppleScriptRunner {
    struct Failure: Error {
        /// The AppleScript error number, for example -1743 when Automation access was denied.
        let number: Int
        /// AppleScript's own wording. Gotcha: it can quote the script, and with it a page
        /// address. Never show it, and log it as private only.
        let message: String

        static let notPermitted = BrowserLook.notPermittedErrorNumber
        /// The other app did not answer within the script's `with timeout`.
        static let timedOut = -1712
    }

    /// The scripts that are run again and again, compiled once and kept by their source.
    private static var compiledScripts: [String: NSAppleScript] = [:]

    /// Runs a script that is used once, such as one with an address written into it.
    static func run(_ source: String) throws(Failure) -> String {
        try execute(try compile(source))
    }

    /// Runs a script whose source never changes, compiling it only the first time.
    ///
    /// Gotcha: only for a fixed set of sources. Each new one stays in memory for good.
    static func runCompiledOnce(_ source: String) throws(Failure) -> String {
        if let script = compiledScripts[source] {
            return try execute(script)
        }
        let script = try compile(source)
        compiledScripts[source] = script
        return try execute(script)
    }

    /// `text` as an AppleScript string literal, quotes included.
    ///
    /// Gotcha: window identifiers come from the browser and addresses contain user data. They
    /// are put into script source, so backslashes and quotes must be escaped or they could
    /// end the string and run as script.
    static func literal(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func compile(_ source: String) throws(Failure) -> NSAppleScript {
        guard let script = NSAppleScript(source: source) else {
            throw Failure(number: 0, message: "The script could not be created.")
        }
        var errorInfo: NSDictionary?
        guard script.compileAndReturnError(&errorInfo) else {
            throw failure(from: errorInfo)
        }
        return script
    }

    private static func execute(_ script: NSAppleScript) throws(Failure) -> String {
        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            throw failure(from: errorInfo)
        }
        return result.stringValue ?? ""
    }

    private static func failure(from errorInfo: NSDictionary?) -> Failure {
        Failure(
            number: errorInfo?[NSAppleScript.errorNumber] as? Int ?? 0,
            message: errorInfo?[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error."
        )
    }
}
