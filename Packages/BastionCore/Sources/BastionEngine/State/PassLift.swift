import BastionCore
import Foundation

/// A limit or a schedule that an emergency pass lifted, and the usage day it was used in.
/// Kept outside `DailyUsage` for the same reason as `OpenTimer`: it is about blocking, not
/// counting.
///
/// Every associated value is labelled: the labels are the keys in the saved state file.
enum PassLift: Sendable, Codable, Equatable {
    /// Lifted for the rest of the usage day that started at `dayStartedAt`.
    case limit(limitID: UUID, dayStartedAt: TrustedInstant)
    /// Lifted until the window that was open closes, or until the usage day that started at
    /// `dayStartedAt` ends, whichever comes first.
    case schedule(scheduleID: UUID, dayStartedAt: TrustedInstant)

    var target: EmergencyPassTarget {
        switch self {
        case .limit(let limitID, _):
            .limit(limitID: limitID)
        case .schedule(let scheduleID, _):
            .schedule(scheduleID: scheduleID)
        }
    }

    var dayStartedAt: TrustedInstant {
        switch self {
        case .limit(_, let start), .schedule(_, let start):
            start
        }
    }
}
