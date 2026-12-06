/// Whether the app can see usage right now, as it tells the daemon once a second
/// (`UsageReport`, `DaemonRequest.reportUsage`). The daemon decides what each one means;
/// none of them can make it count less than it would without the report.
///
/// A browser Bastion cannot read that is in front blocks limited sites at once, while a
/// moment in which the app cannot see keeps the allowance of
/// `PolicyLimits.usageSilenceBeforeBlocking`.
public enum UsageMeasurement: String, Sendable, Codable, Equatable {
    /// The app sees what is in front, and the report names the limits in use.
    case measuring
    /// The app cannot see for a moment: a browser Bastion reads did not answer, the app has
    /// no snapshot from the daemon yet, or this login session is not the one on the screen.
    /// The daemon treats it like silence: limited sites are blocked once it has lasted
    /// `PolicyLimits.usageSilenceBeforeBlocking`.
    ///
    /// Gotcha: another login session's copy of the app sends this every second while the
    /// copy on the screen measures. Blocking at once here would block and unblock limited
    /// sites (and rewrite the hosts file) every second.
    case interrupted
    /// Usage cannot be measured while this lasts: a browser whose tabs Bastion cannot read
    /// is in front. The daemon blocks limited sites at once and charges nothing for the
    /// time, until a report measures again.
    ///
    /// Gotcha: this must not count as silence. If it did, the block would come only after the
    /// allowance, and switching to another app every 8 to 9 s would start the allowance again
    /// each time: time in Firefox would never be charged and never blocked.
    case unmeasurable

    /// Gotcha: a value this build does not know (a later build, a damaged request) is read
    /// as `.unmeasurable`, the side that blocks. Decoding never fails on it. A report that
    /// lacks the field altogether (an older app) fails to decode as a whole and is refused,
    /// which to the daemon is silence: limited sites are blocked after the allowance.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = UsageMeasurement(rawValue: rawValue) ?? .unmeasurable
    }
}
