import AppKit
import BastionCore
import SwiftUI

/// One browser on the Browser access step: its own icon, its name, and on the right what
/// Bastion may do with it, or the button that asks. 44 pt high with a hairline above; the
/// right-hand side changes in place and the row never moves.
struct BrowserAccessRow: View {
    let name: String
    /// The browser's icon; `nil` draws a plain rounded square in its place.
    let icon: NSImage?
    let state: BrowserAccessState
    /// `false` in the preview renderer: the spinner stands still.
    let isLive: Bool
    let allow: () -> Void
    let openSystemSettings: () -> Void

    @Environment(\.bastionAccent) private var accent
    /// Set once the row is on screen, so only an "Allowed" that comes while the person
    /// watches draws its check on.
    @State private var hasAppeared = false

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                iconView
                Text(name)
                    .typeScale(.body, weight: .medium)
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing
                    .frame(minWidth: 170, alignment: .trailing)
                    .animation(.easeInOut(duration: CheckMark.crossfadeDuration), value: state)
            }
            .frame(height: 43)
        }
        .onAppear { hasAppeared = true }
    }

    @ViewBuilder private var iconView: some View {
        if let icon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.bastionSurfaceSelected)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch state {
        case .allowed:
            HStack(spacing: 6) {
                DrawnCheckMark(size: 12, color: accent.foreground, drawsOn: hasAppeared)
                Text("Allowed")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            .transition(.opacity)
        case .asking:
            HStack(spacing: 6) {
                SpinnerRing(size: 12, spins: isLive)
                Text("Waiting for macOS")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
            .transition(.opacity)
        case .askable:
            Button("Allow", action: allow)
                .buttonStyle(OutlinedPillButtonStyle(size: .compact))
                .accessibilityLabel("Allow Bastion to control \(name)")
                .transition(.opacity)
        case .denied:
            HStack(spacing: 10) {
                Text("Not allowed")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
                Button("Open System Settings", action: openSystemSettings)
                    .buttonStyle(OutlinedPillButtonStyle(size: .compact))
            }
            .transition(.opacity)
        }
    }
}
