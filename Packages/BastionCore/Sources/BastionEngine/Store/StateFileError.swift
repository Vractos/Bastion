public enum StateFileError: Error, Equatable {
    /// The file was written by a newer Bastion than this one.
    case newerSchema(found: Int, supported: Int)
}
