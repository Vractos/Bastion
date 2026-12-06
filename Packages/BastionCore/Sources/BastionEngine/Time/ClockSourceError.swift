public enum ClockSourceError: Error, Equatable {
    /// `kern.bootsessionuuid` could not be read. Without it the daemon cannot tell one boot
    /// from the next, so it must not start guessing.
    case bootSessionUnavailable(errno: Int32)
    /// The continuous clock returned no value.
    case continuousClockUnavailable
}
