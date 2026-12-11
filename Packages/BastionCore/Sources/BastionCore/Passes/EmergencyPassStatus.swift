import Foundation

/// The emergency passes as the app may know them: how many a week, how many are left, when
/// the next one comes back, and what the passes used have lifted.
public struct EmergencyPassStatus: Sendable, Codable, Equatable {
    /// Passes a week, as set (`PolicyLimits.emergencyPassesPerWeek`). 0 means passes are off.
    public let perWeek: Int
    /// Passes that can be used now.
    public let left: Int
    /// When the oldest pass used in the last week comes back, as a wall time; `nil` when none
    /// is out. A display value: whether a pass is back is decided on the daemon's trusted
    /// clock.
    public let nextBackTime: Date?
    /// The limits a pass lifted for the rest of today.
    public let liftedLimitIDs: Set<UUID>
    /// The schedules a pass lifted until their window closes.
    public let liftedScheduleIDs: Set<UUID>

    public init(
        perWeek: Int, left: Int, nextBackTime: Date?, liftedLimitIDs: Set<UUID>, liftedScheduleIDs: Set<UUID>
    ) {
        self.perWeek = perWeek
        self.left = left
        self.nextBackTime = nextBackTime
        self.liftedLimitIDs = liftedLimitIDs
        self.liftedScheduleIDs = liftedScheduleIDs
    }

    /// Passes off, none used: what a status from before passes reads as.
    public static let off = EmergencyPassStatus(
        perWeek: 0, left: 0, nextBackTime: nil, liftedLimitIDs: [], liftedScheduleIDs: []
    )

    public var isOn: Bool { perWeek > 0 }

    /// The same status with the time a pass comes back kept from `previous` while it is the
    /// same time (`WallTimeJitter`), so the views are not redrawn every second.
    public func steadied(after previous: EmergencyPassStatus?) -> EmergencyPassStatus {
        guard let nextBackTime else {
            return self
        }
        return EmergencyPassStatus(
            perWeek: perWeek,
            left: left,
            nextBackTime: WallTimeJitter.steadied(nextBackTime, after: previous?.nextBackTime),
            liftedLimitIDs: liftedLimitIDs,
            liftedScheduleIDs: liftedScheduleIDs
        )
    }

    /// Whether a pass lifted what this target names.
    public func hasLifted(_ target: EmergencyPassTarget) -> Bool {
        switch target {
        case .session:
            false
        case .limit(let limitID):
            liftedLimitIDs.contains(limitID)
        case .schedule(let scheduleID):
            liftedScheduleIDs.contains(scheduleID)
        }
    }
}
