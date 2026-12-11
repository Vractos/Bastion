import BastionCore
import SwiftUI

/// Normal or Locked, on the Now screen and in the preset editor.
struct StrictnessPicker: View {
    @Binding var strictness: SessionStrictness

    var body: some View {
        GlassSegmentedPicker(
            "Strictness",
            options: [
                .init(value: SessionStrictness.normal, title: "Normal"),
                .init(value: SessionStrictness.locked, title: "Locked", icon: .smallPadlock),
            ],
            selection: $strictness, optionWidth: 92
        )
    }
}
