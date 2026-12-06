import AppKit
import SwiftUI

/// The switch on the guide panel's replica row: System Settings' own switch, drawn, with a
/// ring in Bastion's accent around it that says "this one".
///
/// While the switch is off, the ring swells and fades twice (1.6 s a cycle) when it first
/// appears, then rests as a still ring, so it catches the eye once and does not keep
/// pulling at it. With Reduce Motion it is a still ring from the start. Once the switch is
/// on, the ring fades away.
///
/// Not a control: the person turns on the real switch in System Settings.
struct SettingsGuideSwitch: View {
    /// Whether the switch is drawn on: the knob on the right on the system accent colour.
    let isOn: Bool
    /// Whether the ring pulses when it appears. `false` draws it at rest at once (the preview
    /// renderer, the done state).
    let pulses: Bool

    /// The off track. White at 15 % on dark, as System Settings draws it; on light a faint
    /// grey, so the white knob still stands out.
    private static let offTrack = Color(dark: 0xFFFFFF, darkAlpha: 0.15, light: 0x000000, lightAlpha: 0.1)

    @Environment(\.bastionAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// Counts the pulses asked for; a new value plays the two cycles once.
    @State private var pulseRun = 0

    var body: some View {
        ZStack {
            track
            ring
        }
        .frame(width: 52, height: 34)
        // A picture of a switch in another app: VoiceOver gets the sentence beside it instead.
        .accessibilityHidden(true)
        .onAppear {
            if pulses && !reducesMotion {
                pulseRun += 1
            }
        }
    }

    private var track: some View {
        Capsule()
            // Gotcha: the system's accent colour, not Bastion's. The replica is System
            // Settings' switch, and that is the colour the person will see it turn.
            .fill(isOn ? Color(nsColor: .controlAccentColor) : SettingsGuideSwitch.offTrack)
            .frame(width: 38, height: 22)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                    .padding(2)
            }
    }

    private var ring: some View {
        Capsule()
            .strokeBorder(accent.fill.opacity(0.7), lineWidth: 2)
            .frame(width: 52, height: 34)
            // Swells to 110 % while fading to a third, and comes back: twice, then at rest.
            .keyframeAnimator(initialValue: 0.0, trigger: pulseRun) { content, swell in
                content
                    .scaleEffect(1 + 0.1 * swell)
                    .opacity(1 - 0.65 * swell)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1, duration: 0.8)
                    CubicKeyframe(0, duration: 0.8)
                    CubicKeyframe(1, duration: 0.8)
                    CubicKeyframe(0, duration: 0.8)
                }
            }
            .opacity(isOn ? 0 : 1)
    }
}
