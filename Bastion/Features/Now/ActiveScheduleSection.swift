import BastionCore
import BastionWording
import SwiftUI

/// In the status column of the idle Now screen: a schedule whose window is open, until when,
/// and which lists it already blocks.
struct ActiveScheduleSection: View {
    let definition: ScheduleDefinition
    /// Every list, to name the ones the schedule blocks.
    let lists: [BlockList]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusColumnHeader(
                label: "Active schedule",
                headline: "\(definition.name) until \(ScheduleText.time(atMinute: definition.endMinute))"
            )
            Text(detail)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var detail: String {
        ScheduleText.alreadyBlocks(definition, in: lists)
    }
}
