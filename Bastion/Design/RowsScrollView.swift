import SwiftUI

/// The scrolling rows of a screen (limits, schedules), from where they start to the
/// bottom of the screen, beside a scroll bar (`ColumnScrollView`).
struct RowsScrollView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ColumnScrollView {
            VStack(spacing: 0) {
                content
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
