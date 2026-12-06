import BastionCore
import SwiftUI

/// Shown in place of a screen while there is no snapshot from the daemon yet.
struct ConnectionNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .typeScale(.headline, weight: .medium)
                .foregroundStyle(Color.bastionText)
            Text(detail)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
        }
        .frame(maxWidth: 480, alignment: .leading)
    }

    private var title: String {
        switch model.connection {
        case .connecting, .connected: "Connecting to Bastion…"
        case .daemonUnavailable: "Bastion is holding its blocks"
        case .unreachable: "Bastion’s background service cannot be reached"
        }
    }

    private var detail: String {
        switch model.connection {
        case .connecting, .connected:
            "Waiting for the background service to answer."
        case .daemonUnavailable(let reason):
            "\(reason) What was blocked stays blocked, and nothing can be changed until this is resolved."
        case .unreachable(let detail):
            detail
        }
    }
}
