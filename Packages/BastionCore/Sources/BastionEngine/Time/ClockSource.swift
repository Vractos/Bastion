/// Where `ClockReading`s come from. The daemon uses `SystemClockSource`; tests drive their own.
///
/// Reading can fail, and callers must then do nothing rather than carry on with a made-up
/// time: a single reading of "zero seconds since boot" followed by a real one would look like
/// the whole uptime had passed, and end every timer at once.
public protocol ClockSource: Sendable {
    func reading() throws(ClockSourceError) -> ClockReading
}
