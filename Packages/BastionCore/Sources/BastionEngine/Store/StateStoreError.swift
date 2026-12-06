public enum StateStoreError: Error, Equatable {
    /// Neither the state file nor its backup could be read.
    case unreadable(primaryProblem: String, backupProblem: String)
}
