import SwiftUI

/// A `PendingLabel` that says how long a waiting change still waits (`Removed in 23 h`),
/// worded again once a second.
///
/// Gotcha: the daemon's snapshot says when a change applies, not how long is left, so it
/// stays the same from one second to the next and the screen around this label is not
/// redrawn. The label counts down on its own, as the session's countdowns do, and keeps
/// counting from the last snapshot while the daemon does not answer.
struct PendingWaitLabel: View {
    private let spacing: CGFloat
    private let text: (Date) -> String
    private let spokenText: ((Date) -> String)?

    /// `text` words the wait as it is at the moment it is given. `spokenText`, when given,
    /// is what VoiceOver reads instead.
    init(spacing: CGFloat = 6, text: @escaping (Date) -> String, spokenText: ((Date) -> String)? = nil) {
        self.spacing = spacing
        self.text = text
        self.spokenText = spokenText
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let spokenText {
                PendingLabel(text(context.date), spacing: spacing)
                    .accessibilityLabel(spokenText(context.date))
            } else {
                PendingLabel(text(context.date), spacing: spacing)
            }
        }
    }
}
