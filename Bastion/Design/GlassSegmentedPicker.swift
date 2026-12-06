import SwiftUI

/// Choose exactly one of a few options: a capsule track, and the chosen option sitting on
/// a thumb of system Liquid Glass.
///
/// Gotcha: the thumb is neutral glass, not accent-coloured. The accent is reserved for the
/// one primary action and for session state; a tint here made every control amber.
struct GlassSegmentedPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String
        var icon: LineIcon.Glyph?

        var id: Value { value }
    }

    /// What the control sets ("Strictness"), for VoiceOver. On screen it is usually the label
    /// the caller shows above the control.
    private let title: String
    private let options: [Option]
    @Binding private var selection: Value
    /// Give every option the same width, as the Strictness control does.
    private let optionWidth: CGFloat?
    /// From the edge of an option to its title, when the options fit their titles.
    private let optionInset: CGFloat

    @Namespace private var thumb
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// - Parameter optionInset: 14 by default; less where two controls share a row, as
    ///   the opens a day and the minutes each of the limit editor do.
    init(
        _ title: String, options: [Option], selection: Binding<Value>, optionWidth: CGFloat? = nil,
        optionInset: CGFloat = 14
    ) {
        self.title = title
        self.options = options
        _selection = selection
        self.optionWidth = optionWidth
        self.optionInset = optionInset
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                segment(for: option, isChosen: option.value == selection)
            }
        }
        .padding(2)
        .background(Color.bastionSurface, in: .capsule)
        // With Reduce Motion the thumb jumps to the chosen option instead of sliding there.
        .animation(reducesMotion ? nil : .snappy(duration: 0.2), value: selection)
        // Gotcha: drawn as separate buttons, the options were read one by one with no
        // setting name ("Locked, button, selected"). VoiceOver gets a stock segmented
        // picker instead, named after the setting; what is drawn does not change.
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(options) { option in
                    Text(option.title).tag(option.value)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func segment(for option: Option, isChosen: Bool) -> some View {
        Button {
            selection = option.value
        } label: {
            label(for: option)
                .typeScale(.body, weight: isChosen ? .medium : .regular)
                .foregroundStyle(isChosen ? Color.bastionText : Color.bastionTextSecondary)
                .padding(.horizontal, optionWidth == nil ? optionInset : 0)
                .frame(width: optionWidth, height: 28)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .background {
            if isChosen {
                Capsule()
                    .fill(Color.bastionThumb)
                    .glassEffect(.regular, in: .capsule)
                    .matchedGeometryEffect(id: "thumb", in: thumb)
            }
        }
    }

    @ViewBuilder
    private func label(for option: Option) -> some View {
        if let icon = option.icon {
            HStack(spacing: 6) {
                LineIcon(icon)
                    .sized()
                Text(option.title)
            }
        } else {
            Text(option.title)
        }
    }
}
