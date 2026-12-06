import AppKit
import SwiftUI

/// What the guide panel beside System Settings shows (`SettingsGuidePanel`): the mark and a
/// close button, a picture of the switch to turn on with a ring around it, what to do and
/// why, and a line that waits for the switch. Once the switch is on, the same panel says so
/// ("Bastion is allowed", "Back to Bastion…") before it closes.
///
/// 300 pt wide; the height follows the words.
struct SettingsGuideView: View {
    private let guide: SettingsGuide
    private let isDone: Bool
    /// Whether the ring pulses, the spinner turns and the check draws on. Only the preview
    /// renderer turns this off.
    private let isAnimated: Bool
    private let onClose: () -> Void

    /// The replica row's fill: white at 4 % on dark, as System Settings draws a row; a faint
    /// grey on light.
    private static let rowFill = Color(dark: 0xFFFFFF, darkAlpha: 0.04, light: 0x000000, lightAlpha: 0.04)
    /// Black at 50 % on dark. On light the window colour's darkest tone at 16 %: black at
    /// half would read as a hole in a light desktop.
    private static let shadow = Color(dark: 0x000000, darkAlpha: 0.5, light: 0x1B1A18, lightAlpha: 0.16)
    private static let cornerRadius: CGFloat = 16

    @Environment(\.bastionAccent) private var accent

    init(guide: SettingsGuide, isDone: Bool, onClose: @escaping () -> Void) {
        self.guide = guide
        self.isDone = isDone
        self.onClose = onClose
        isAnimated = true
    }

    #if DEBUG
        /// A panel that holds still, for the preview renderer (`Bastion/Previews`): the ring
        /// at rest, the spinner stopped and the check drawn whole.
        init(guide: SettingsGuide, isDone: Bool, isAnimated: Bool, onClose: @escaping () -> Void) {
            self.guide = guide
            self.isDone = isDone
            self.onClose = onClose
            self.isAnimated = isAnimated
        }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            replica
            words
            status
        }
        // Gotcha: 17, not 16. The 300 pt include a 1 pt edge around 16 pt of padding, and the
        // edge here is an overlay that takes no room. Content is 266 pt wide either way.
        .padding(17)
        .frame(width: 300, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            let shape = RoundedRectangle(cornerRadius: SettingsGuideView.cornerRadius)
            ZStack {
                // A shadow 40 blurred and 16 down: SwiftUI's radius is about half the blur.
                // Outside the panel only: the fill is 95 % opaque.
                shape.outsideShadow(color: SettingsGuideView.shadow, radius: 20, y: 16)
                shape.fill(Color.bastionSurface.opacity(0.95))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: SettingsGuideView.cornerRadius).strokeBorder(Color.bastionGlassEdge))
        // The switch turning on, the words and the status line change together, in place.
        .animation(.easeOut(duration: CheckMark.crossfadeDuration), value: isDone)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            ClosedGateMark()
                .fill(Color.bastionTextSecondary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text("Bastion")
                .typeScale(.body, weight: .semibold)
                .foregroundStyle(Color.bastionText)
            Spacer(minLength: 8)
            closeButton
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Path { path in
                path.move(to: CGPoint(x: 1.5, y: 1.5))
                path.addLine(to: CGPoint(x: 8.5, y: 8.5))
                path.move(to: CGPoint(x: 8.5, y: 1.5))
                path.addLine(to: CGPoint(x: 1.5, y: 8.5))
            }
            .stroke(Color.bastionTextTertiary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            .frame(width: 10, height: 10)
            // A 20 pt target around the 10 pt cross, without making the header taller.
            .padding(5)
            .contentShape(.rect)
            .padding(-5)
        }
        .buttonStyle(.plain)
        // Gotcha: the panel never becomes the key window (it is borderless and must not take
        // focus from System Settings), so every click on it is the click that would only
        // bring a window forward. Without this, the first click on × does nothing.
        .allowsWindowActivationEvents()
        .accessibilityLabel("Close")
    }

    private var replica: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(guide.replicaHeader)
            HStack(alignment: .center, spacing: 10) {
                replicaIcon
                Text(guide.replicaRowName)
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SettingsGuideSwitch(isOn: isDone, pulses: isAnimated && !isDone)
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(SettingsGuideView.rowFill, in: .rect(cornerRadius: 8))
        }
        // Gotcha: 15, not 14: the card's 1 pt border is an overlay, as on the panel.
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bastionWindow, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.bastionBorder))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In System Settings, under \(guide.replicaHeader): the switch for \(guide.replicaRowName)")
        .accessibilityValue(isDone ? "On" : "Off")
    }

    @ViewBuilder private var replicaIcon: some View {
        if let icon = guide.replicaIcon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.bastionSurfaceSelected)
                .frame(width: 16, height: 16)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isDone ? "Bastion is allowed" : guide.title)
                .typeScale(.headline, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .contentTransition(.opacity)
            Text(isDone ? "You can close System Settings." : guide.detail)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextSecondary)
                .contentTransition(.opacity)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: some View {
        HStack(alignment: .center, spacing: 8) {
            if isDone {
                // Draws on when the switch turns on (after the spinner's crossfade); whole at
                // once with Reduce Motion or in the preview renderer.
                DrawnCheckMark(size: 14, color: accent.foreground, drawsOn: isAnimated)
                    .transition(.opacity)
            } else {
                SpinnerRing(size: 14, spins: isAnimated)
                    .transition(.opacity)
            }
            Text(isDone ? "Back to Bastion…" : "Waiting for the switch…")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .contentTransition(.opacity)
        }
        // The hairline's 1 pt and the 12 pt under it.
        .padding(.top, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

}
