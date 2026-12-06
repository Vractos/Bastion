import Foundation

/// The last open of an opens limit. The gap before the next one counts from `endedAt`.
///
/// Gotcha: kept outside `DailyUsage` on purpose. The daily reset replaces that value whole,
/// which would end an open that runs past midnight and erase the gap. An open started before
/// midnight counts against that day; the gap carries over.
public struct OpenTimer: Sendable, Codable, Equatable {
    public let limitID: UUID
    public let startedAt: TrustedInstant
    /// When it ends unless the limit is lowered meanwhile: never moved later.
    public let plannedEnd: TrustedInstant
    /// When it really ended; `nil` while it may still run.
    public internal(set) var endedAt: TrustedInstant?
}
