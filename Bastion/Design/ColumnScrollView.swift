import SwiftUI

/// A scroll view for a column of the window: it reaches into the margin on the right by
/// `MainWindow.scrollBarRoom` and its content keeps the width of the column
/// (`besideScrollBar`), so a scroll bar sits beside the content and not on its buttons, and
/// never makes it narrower. Each screen adds how it bounces and where it ends.
struct ColumnScrollView<Content: View>: View {
    private let content: Content
    /// The scroll view's width, which reaches `MainWindow.scrollBarRoom` past the column.
    @State private var scrollViewWidth: CGFloat?

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .besideScrollBar(scrollViewWidth: scrollViewWidth)
                // Gotcha: without this the content, narrower than the scroll view, was not
                // drawn at all in the preview pictures.
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { scrollViewWidth = $0 }
        .padding(.trailing, -MainWindow.scrollBarRoom)
    }
}
