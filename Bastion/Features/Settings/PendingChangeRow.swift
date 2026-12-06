import SwiftUI

/// One queued change: the accent clock that marks pending state, what changes and when,
/// and the way to cancel it.
struct PendingChangeRow: View {
    let title: String
    /// When it applies, worded for the moment given (`TakesEffectText`).
    let detail: (Date) -> String
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            LineIcon(.clock)
                .sized()
                .foregroundStyle(.bastionAccent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .typeScale(.body, weight: .medium)
                    .foregroundStyle(Color.bastionText)
                // Gotcha: the snapshot says when the change applies, not how long is left,
                // so this line counts down on its own (see `PendingWaitLabel`).
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(detail(context.date))
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Cancel", action: cancel)
                .buttonStyle(OutlinedPillButtonStyle(width: 64))
                .accessibilityLabel("Cancel: \(title)")
        }
        .padding(.vertical, 12)
    }
}
