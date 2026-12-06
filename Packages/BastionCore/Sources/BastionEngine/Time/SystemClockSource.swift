import Foundation

/// The Mac's real clocks.
public struct SystemClockSource: ClockSource {
    private let bootSession: String

    /// Reads the boot session once: it cannot change while this process is alive.
    public init() throws(ClockSourceError) {
        bootSession = try SystemClockSource.readBootSession()
    }

    public func reading() throws(ClockSourceError) -> ClockReading {
        let wallTime = Date()
        return ClockReading(
            bootSession: bootSession,
            secondsSinceBoot: try SystemClockSource.continuousSeconds(),
            wallTime: wallTime,
            utcOffset: SystemClockSource.utcOffset(at: wallTime)
        )
    }

    /// Gotcha: the time zone is cached per process. A daemon that runs for weeks would
    /// keep the zone it started in, and schedules would be off after travelling. The
    /// cache is therefore dropped before each read.
    private static func utcOffset(at wallTime: Date) -> Int {
        NSTimeZone.resetSystemTimeZone()
        return NSTimeZone.system.secondsFromGMT(for: wallTime)
    }

    /// Gotcha: `CLOCK_MONOTONIC_RAW` keeps counting while the Mac sleeps, which is what a
    /// session needs (50 minutes are 50 minutes, lid open or closed). `CLOCK_UPTIME_RAW`
    /// looks similar but stops during sleep. A result of zero means the call failed.
    private static func continuousSeconds() throws(ClockSourceError) -> TimeInterval {
        let nanoseconds = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        guard nanoseconds > 0 else {
            throw .continuousClockUnavailable
        }
        return Double(nanoseconds) / 1_000_000_000
    }

    private static func readBootSession() throws(ClockSourceError) -> String {
        let name = "kern.bootsessionuuid"
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            throw .bootSessionUnavailable(errno: errno)
        }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            throw .bootSessionUnavailable(errno: errno)
        }
        // The value is a NUL-terminated C string.
        return String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
}
