/// Whether the daemon managed to make its decisions stick. Sent with every status, so the app
/// can warn instead of showing a block that would not survive a restart.
public struct DaemonHealth: Sendable, Codable, Equatable {
    /// `false` while the latest state is only in memory (disk full, directory unwritable).
    /// A restart in that condition loses whatever changed since the last successful save.
    public let isStateSaved: Bool
    /// `false` while the hosts file could not be brought in line with what is blocked.
    public let isHostsFileEnforced: Bool

    public init(isStateSaved: Bool, isHostsFileEnforced: Bool) {
        self.isStateSaved = isStateSaved
        self.isHostsFileEnforced = isHostsFileEnforced
    }

    public static let healthy = DaemonHealth(isStateSaved: true, isHostsFileEnforced: true)
}
