import BastionCore
import SwiftUI

/// One day from midnight to midnight as a thin line, with the blocked hours filled in. A
/// window that runs past midnight shows as two parts: the early morning and the late evening.
struct ScheduleDayBar: View {
    let definition: ScheduleDefinition
    /// In the accent while the window is open; quiet otherwise.
    let isActive: Bool

    @Environment(\.bastionAccent) private var accent

    var body: some View {
        Capsule()
            .fill(Color.bastionBorder)
            .frame(height: 3)
            .overlay {
                GeometryReader { proxy in
                    ForEach(parts, id: \.start) { part in
                        Capsule()
                            .fill(isActive ? accent.foreground : Color.bastionTextTertiary)
                            .frame(width: max(3, proxy.size.width * part.length), height: 3)
                            .offset(x: proxy.size.width * part.start)
                    }
                }
            }
            .accessibilityHidden(true)
    }

    /// Where each filled part starts and how long it is, as fractions of the day.
    private var parts: [(start: CGFloat, length: CGFloat)] {
        let day = CGFloat(WeekMoment.minutesPerDay)
        let start = CGFloat(definition.startMinute)
        let end = CGFloat(definition.endMinute)
        guard definition.runsPastMidnight else {
            return [(start / day, (end - start) / day)]
        }
        let evening = (start: start / day, length: (day - start) / day)
        return end > 0 ? [(0, end / day), evening] : [evening]
    }
}
