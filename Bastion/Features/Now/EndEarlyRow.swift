import BastionWording
import SwiftUI

/// The bottom of a running Normal session: the way to ask for an early end, and how long it
/// takes.
struct EndEarlyRow: View {
    let wait: Double
    let requestEnd: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button("End early…", action: requestEnd)
                .buttonStyle(OutlinedPillButtonStyle(size: .regular))
                .fixedSize()
            Text(explanation)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }

    private var explanation: String {
        CooldownText.endEarlyNote(endEarlyWait: wait)
    }
}
