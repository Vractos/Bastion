import BastionWording
import SwiftUI

/// Today's date and the time, as the Now screen shows them in its title row
/// ("Thursday 19 November · 14:42"). From the system clock; the order of day and month and
/// the 12 or 24-hour time follow the system's settings.
struct CurrentDateText: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text("\(day(of: context.date)) · \(context.date.clockTime())")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .lineLimit(1)
        }
    }

    private func day(of date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
