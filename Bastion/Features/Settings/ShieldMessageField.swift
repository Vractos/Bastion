import BastionCore
import SwiftUI

/// The "Your own" option's text field, with a count of the characters left. Typing in it
/// chooses "Your own".
///
/// Gotcha: focus alone does not choose it, although the plan said so. This is the only text
/// field on the Settings screen, so pressing Tab there moves focus straight from the
/// sidebar into it (radios, switches and menus are not in the Tab loop without Full
/// Keyboard Access). Choosing on focus would switch every new shield to an empty message
/// without the person noticing. Clicking the option's radio button still chooses it.
struct ShieldMessageField: View {
    @Environment(AppPreferences.self) private var preferences

    /// What the field shows. Gotcha: its own state, not a binding to the preferences. When
    /// typing goes past the cap, the capped text equals the saved one, the model does not
    /// change, and a bound field would go on showing the extra characters. Capping this
    /// state in `onChange` makes the field drop them.
    @State private var text: String
    @FocusState private var isFocused: Bool

    init(initialText: String) {
        text = initialText
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Your own message", text: $text, prompt: prompt)
                .textFieldStyle(.plain)
                .typeScale(.body)
                .foregroundStyle(Color.bastionText)
                .focused($isFocused)
                .accessibilityLabel("Your own message")
            Text("\(text.count)/\(ShieldMessage.maximumLength)")
                .font(.system(size: 11))
                .monospacedDigit()
                .lineHeight(.exact(points: 14))
                .foregroundStyle(Color.bastionTextTertiary)
                .accessibilityLabel("\(text.count) of \(ShieldMessage.maximumLength) characters")
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Color.bastionSurface, in: .rect(cornerRadius: 6))
        .overlay {
            // The focused field: the system blue edge with a soft ring around it.
            // Radios and focus follow the system accent, not Bastion's.
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isFocused ? Color.accentColor.opacity(0.7) : Color.bastionBorder)
        }
        .background {
            if isFocused {
                RoundedRectangle(cornerRadius: 7.5)
                    .stroke(Color.accentColor.opacity(0.35), lineWidth: 3)
                    .padding(-1.5)
            }
        }
        .onChange(of: text) { _, typed in
            let limited = ShieldMessage.limited(typed)
            guard limited == typed else {
                // Runs this again with the capped text, which then is saved.
                text = limited
                return
            }
            // Gotcha: also called when the text is set without typing. Only a real edit
            // may choose "Your own".
            guard limited != preferences.ownShieldMessage else {
                return
            }
            preferences.setOwnShieldMessage(limited)
            // Only when it changes: every keystroke lands here, and the choice is saved.
            if preferences.shieldMessageChoice != .own {
                preferences.setShieldMessageChoice(.own)
            }
        }
    }

    private var prompt: Text {
        Text("Your own words").foregroundStyle(Color.bastionTextTertiary)
    }
}
