import BastionCore
import BastionWording
import SwiftUI

/// The seven days as pills, Monday first; any number can be chosen.
struct WeekdayChips: View {
    @Binding var selection: Set<Weekday>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Weekday.mondayFirst, id: \.self) { weekday in
                chip(for: weekday, isChosen: selection.contains(weekday))
            }
        }
    }

    private func chip(for weekday: Weekday, isChosen: Bool) -> some View {
        Button {
            selection.toggle(weekday)
        } label: {
            Text(ScheduleText.shortName(of: weekday))
                .typeScale(.body, weight: isChosen ? .medium : .regular)
                .foregroundStyle(isChosen ? Color.bastionText : Color.bastionTextSecondary)
                .frame(width: 46, height: 30)
                .chip(isChosen: isChosen)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ScheduleText.fullName(of: weekday))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
