import SwiftUI

/// One labelled group of an editor sheet: the label above, the controls under it.
struct EditorGroup<Content: View>: View {
    private let label: String
    private let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel(label)
            content
        }
    }
}
