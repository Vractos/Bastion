import AppKit
import OSLog
import SwiftUI

/// A Terminal command in a box, with Copy beside it: what to run when the background service
/// does not answer. Copy puts the command on the pasteboard and reads "Copied" for 1.5 s.
struct CommandBox: View {
    private static let copiedDuration = Duration.milliseconds(1500)

    private let command: String

    /// Counts the copies, so each one starts its own 1.5 s of "Copied" (`task(id:)`).
    @State private var copies = 0
    @State private var showsCopied = false

    init(_ command: String) {
        self.command = command
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(command)
                .font(.system(size: 12, design: .monospaced))
                .lineHeight(.exact(points: 16))
                .foregroundStyle(Color.bastionText)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            CaptionTextButton(showsCopied ? "Copied" : "Copy", weight: .medium, color: .bastionTextSecondary) {
                copy()
            }
            .accessibilityLabel(showsCopied ? "Copied" : "Copy the command")
        }
        // 10, 14 and 12, plus the 1 pt border, which is an overlay and takes no room.
        .padding(.vertical, 11)
        .padding(.leading, 15)
        .padding(.trailing, 13)
        .background(Color.bastionSurface, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.bastionBorder, lineWidth: 1))
        .task(id: copies) {
            guard copies > 0 else {
                return
            }
            do {
                try await Task.sleep(for: CommandBox.copiedDuration)
            } catch {
                // Copied again before the time was up: that copy's task takes over.
                return
            }
            showsCopied = false
        }
    }

    private func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if pasteboard.setString(command, forType: .string) {
            showsCopied = true
            copies += 1
        } else {
            AppLog.window.error("The install command could not be put on the pasteboard.")
        }
    }
}
