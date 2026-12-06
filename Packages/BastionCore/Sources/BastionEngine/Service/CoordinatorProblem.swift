/// Something that went wrong around the state (clock, disk, hosts file). The coordinator
/// never swallows these: each one is handed to the `report` closure, which the daemon logs.
/// A problem that persists is reported when it starts or changes, not once a second.
public enum CoordinatorProblem: Sendable, Equatable {
    /// Both saved state files are unreadable. Requests are refused; what the hosts file
    /// already blocks keeps being enforced. Loading is retried.
    case stateUnreadable(String)
    /// There is no saved state, yet the hosts file holds a Bastion section. Starting empty
    /// would unblock all of it, so this is handled like an unreadable state.
    case stateMissingWhileHostsFileHasBlocks
    /// The main state file was missing or damaged; the backup was used.
    case stateRecoveredFromBackup(String)
    /// Saving failed. The state stays in memory and saving is retried on the next tick.
    case stateNotSaved(String)
    /// The hosts file could not be read or written. Retried on the next tick.
    case hostsFileNotEnforced(String)
    /// The Adult content preset is switched on, but its list of sites is not installed, so
    /// the hosts file blocks none of it.
    case adultPresetListMissing
    /// The system clock could not be read. Nothing happens until it can be.
    case clockUnavailable(String)

    /// `true` when the detail may contain names from the user's lists and must stay out of
    /// logs other tools can read. Decoding errors quote the value that failed.
    public var detailIsPrivate: Bool {
        switch self {
        case .stateUnreadable, .stateRecoveredFromBackup:
            true
        case .stateMissingWhileHostsFileHasBlocks, .stateNotSaved, .hostsFileNotEnforced, .adultPresetListMissing,
             .clockUnavailable:
            false
        }
    }
}
