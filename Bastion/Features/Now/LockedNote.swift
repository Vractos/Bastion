import BastionWording
import SwiftUI

/// The bottom of a running Locked session: when it ends, and that it cannot be ended early.
struct LockedNote: View {
    let endTime: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("This session ends on its own at \(endTime.clockTime()). It can’t be ended early.")
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
            Text("You can close this window. Blocking continues.")
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }
}
