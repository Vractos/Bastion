import Foundation

/// The launchd job that keeps the app (the tab watcher) running in the user's session, as the
/// daemon needs to know it to restart the app.
public struct AppAgent: Sendable, Equatable {
    public let label: String
    /// The job's property list. While this file does not exist the app is not installed as a
    /// launch agent, and the daemon leaves it alone.
    public let jobFile: URL

    public init(label: String, jobFile: URL) {
        self.label = label
        self.jobFile = jobFile
    }
}
