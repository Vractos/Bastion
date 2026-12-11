import OSLog

/// The app's log categories. Read them with:
/// `log show --last 5m --predicate 'subsystem == "com.vinicius.Bastion"'`
///
/// Gotcha: never log a site name or an address. The lists are private and the system log can
/// be read by other tools; log what happened, not to which site.
enum AppLog {
    nonisolated static let connection = Logger(subsystem: subsystem, category: "connection")
    nonisolated static let watcher = Logger(subsystem: subsystem, category: "watcher")
    nonisolated static let window = Logger(subsystem: subsystem, category: "window")
    nonisolated static let preferences = Logger(subsystem: subsystem, category: "preferences")
    nonisolated static let notifications = Logger(subsystem: subsystem, category: "notifications")
    nonisolated static let updates = Logger(subsystem: subsystem, category: "updates")
    /// The bastion:// links of the shield's Open button. Never the token or the site.
    nonisolated static let links = Logger(subsystem: subsystem, category: "links")
    /// macOS Focus: the helper shortcut and the Focus filter.
    nonisolated static let focus = Logger(subsystem: subsystem, category: "focus")
    /// Local integrations (Raycast): the status file, the token and start links. Never the token.
    nonisolated static let integrations = Logger(subsystem: subsystem, category: "integrations")
    /// Marks each look of the tab watcher at a browser, so Instruments (os_signpost) can
    /// measure what it costs the main thread. Only browser names, never a page.
    nonisolated static let watcherSignposter = OSSignposter(logger: watcher)

    private nonisolated static let subsystem = "com.vinicius.Bastion"
}
