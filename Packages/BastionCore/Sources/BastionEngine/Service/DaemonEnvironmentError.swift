public enum DaemonEnvironmentError: Error, Equatable {
    /// Not running as root, and no development folder was both allowed and given.
    case mustRunAsRoot
}
