import Foundation

/// App only: which schedule the Schedules screen names as the next to start.
extension Schedule {
    /// The schedule that is not open now and opens soonest after `moment`; `nil` when every
    /// other schedule is open or has no days. On a tie, the first in the user's order.
    public static func nextToOpen(
        among schedules: [Schedule], excludingActive activeIDs: Set<UUID>, from moment: WeekMoment
    ) -> Schedule? {
        let waiting = schedules
            .filter { !activeIDs.contains($0.id) }
            .compactMap { schedule in
                schedule.definition.minutesUntilNextOpening(from: moment).map { (schedule, $0) }
            }
        return waiting.min(by: { $0.1 < $1.1 })?.0
    }
}
