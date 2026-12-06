import BastionWording
import SwiftUI

/// An early end is waiting out its delay: when the session now ends, when it was going to,
/// and the way to take the request back. The clock is in the accent because it is session
/// state; the text is not.
struct EndRequestedRow: View {
    let endTime: Date
    let plannedEndTime: Date
    let keepSession: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Hairline()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        LineIcon(.clock)
                            .sized()
                            .foregroundStyle(.bastionAccent)
                            .accessibilityHidden(true)
                        Text("Ending early at \(endTime.clockTime())")
                            .typeScale(.headline, weight: .medium)
                            .monospacedDigit()
                            .foregroundStyle(Color.bastionText)
                    }
                    Text("It was set to end at \(plannedEndTime.clockTime()).")
                        .typeScale(.body)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Keep session", action: keepSession)
                    .buttonStyle(OutlinedPillButtonStyle(size: .regular))
                    .fixedSize()
            }
        }
    }
}
