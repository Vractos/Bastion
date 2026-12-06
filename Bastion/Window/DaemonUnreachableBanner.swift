import BastionCore
import SwiftUI

/// A line across the top of a screen saying that what it shows may be out of date, because
/// the daemon is not answering or not serving requests. Draws nothing while the snapshot is
/// current (`AppModel.isLive`), and before the first snapshot, where `ConnectionNotice` stands
/// in for the whole screen.
struct DaemonUnreachableBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.hasStatus, let message {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                WarningMark()
                    .accessibilityHidden(true)
                Text(message)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .surfaceBox()
            .accessibilityElement(children: .combine)
        }
    }

    /// `nil` while there is nothing to warn about.
    private var message: String? {
        guard !model.isLive else {
            return nil
        }
        switch model.connection {
        case .daemonUnavailable:
            return "Bastion is holding its blocks and cannot be changed right now. What is shown here may be out of date."
        case .connecting, .connected, .unreachable:
            return "Bastion’s background service cannot be reached. What is shown here may be out of date, and nothing can be changed."
        }
    }
}
