import BastionCore
import BastionWording
import SwiftUI

/// The three lengths and Custom…, with a stepper for a length of one's own. On the Now
/// screen and in the preset editor.
struct SessionLengthPicker: View {
    /// A length offered with one click, or the person's own.
    private enum Choice: Hashable {
        case offered(seconds: Double)
        case custom
    }

    @Binding var duration: Double
    /// Custom… was clicked. A length that is not one of the three shows as Custom… anyway.
    @State private var isCustomChosen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            GlassSegmentedPicker("Duration", options: options, selection: choice)
            if choice.wrappedValue == .custom {
                Stepper(
                    CountText.text(minutes.wrappedValue, one: "minute", other: "minutes"),
                    value: minutes, in: minutesRange, step: 5
                )
                    .fixedSize()
            }
        }
    }

    private var choice: Binding<Choice> {
        Binding(
            get: {
                isCustomChosen || !SessionLengths.durations.contains(duration) ? .custom : .offered(seconds: duration)
            },
            set: { choice in
                switch choice {
                case .offered(let seconds):
                    isCustomChosen = false
                    duration = seconds
                case .custom:
                    isCustomChosen = true
                }
            }
        )
    }

    private var minutes: Binding<Int> {
        Binding(get: { Int(duration / 60) }, set: { duration = Double($0) * 60 })
    }

    private var options: [GlassSegmentedPicker<Choice>.Option] {
        SessionLengths.durations.map { .init(value: .offered(seconds: $0), title: DurationText.label(forDuration: $0)) }
            + [.init(value: .custom, title: "Custom…")]
    }

    private var minutesRange: ClosedRange<Int> {
        Int(PolicyLimits.sessionDuration.lowerBound / 60)...Int(PolicyLimits.sessionDuration.upperBound / 60)
    }
}
