import BastionCore
import SwiftUI

/// One line saying whether Bastion is doing its job. The sidebar footer and the menu bar
/// panel both show this view, so they cannot disagree.
///
/// Gotcha: "on" is only said of what is known right now: the daemon's snapshot is current
/// (`AppModel.isLive`), it reports no problem, and the tab watcher has none. An old snapshot
/// that said all was well proves nothing about the present.
///
/// Gotcha: a problem is in the primary text colour, not the accent, as on the Settings
/// screen. The accent is for the primary action and for session or pending state only.
struct ProtectionSummaryText: View {
    private enum Condition {
        case connecting
        case needsAttention
        case on
    }

    /// The colour while all is well. The menu bar panel passes a brighter one than the
    /// sidebar: it sits on translucent glass, where the quietest grey is hard to read.
    var quietColor = Color.bastionTextTertiary

    @Environment(AppModel.self) private var model

    var body: some View {
        Text(summary)
            .typeScale(.caption)
            .foregroundStyle(condition == .needsAttention ? Color.bastionText : quietColor)
            .lineLimit(1)
    }

    private var condition: Condition {
        if model.connection == .connecting {
            return .connecting
        }
        return model.isProtectionAllWell ? .on : .needsAttention
    }

    private var summary: String {
        switch condition {
        case .connecting: "Connecting…"
        case .needsAttention: "Protection needs attention"
        case .on: "Protection is on"
        }
    }
}
