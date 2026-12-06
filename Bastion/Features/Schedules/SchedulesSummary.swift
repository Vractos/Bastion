import BastionCore
import BastionWording
import SwiftUI

/// The top of the Schedules screen: which schedule is open and until when, and which one
/// starts next.
struct SchedulesSummary: View {
    let schedules: [Schedule]
    /// The schedules open now, as the daemon sees it.
    let activeScheduleIDs: Set<UUID>
    let moment: WeekMoment

    var body: some View {
        let active = StatusSnapshot.activeSchedules(of: schedules, activeIDs: activeScheduleIDs)
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(active.isEmpty ? "Schedules" : "Active now")
            Text(ScheduleText.activeHeadline(active, hasSchedules: !schedules.isEmpty))
                .typeScale(.title, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .lineLimit(1)
            Text(detail)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
                .lineLimit(1)
        }
    }

    private var detail: String {
        if schedules.isEmpty {
            return "A schedule blocks your lists at the same hours every week."
        }
        let next = Schedule.nextToOpen(among: schedules, excludingActive: activeScheduleIDs, from: moment)
        guard let sentence = next.flatMap({ ScheduleText.nextUp($0.definition, from: moment) }) else {
            return "Nothing else is coming up."
        }
        return sentence
    }
}
