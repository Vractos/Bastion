import BastionCore
import Foundation

extension SessionStatus {
    var startTime: Date {
        plannedEndTime.addingTimeInterval(-plannedDuration)
    }

    /// How much of the session has passed at `now`, from 0 to 1.
    ///
    /// Gotcha: measured against the current end, not the planned length. After an early end
    /// is requested the line jumps forward, because less of the session is left.
    func elapsedFraction(at now: Date) -> Double {
        let total = endTime.timeIntervalSince(startTime)
        guard total > 0 else {
            return 1
        }
        return min(max(now.timeIntervalSince(startTime) / total, 0), 1)
    }
}
