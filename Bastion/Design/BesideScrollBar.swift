import SwiftUI

extension View {
    /// Gives the rows of a scroll view that reaches `MainWindow.scrollBarRoom` past its
    /// column the column's own width, whatever room a scroll bar takes.
    ///
    /// Gotcha: a scroll bar that takes up room (a mouse is connected, or "Show scroll bars:
    /// Always") is taken out of the content's width, so a fixed trailing padding would make
    /// the rows that much narrower than what is above them. A fixed width from the scroll
    /// view's own (read with `onGeometryChange`) keeps them where they belong, and the
    /// scroll bar lands in the room beside them. Until that width is known, the padding
    /// stands in, which is right for scroll bars that float over the content.
    func besideScrollBar(scrollViewWidth: CGFloat?) -> some View {
        modifier(BesideScrollBar(scrollViewWidth: scrollViewWidth))
    }
}

private struct BesideScrollBar: ViewModifier {
    let scrollViewWidth: CGFloat?

    func body(content: Content) -> some View {
        // One chain, not an `if`: a branch would build the rows anew once the width is known.
        content
            .padding(.trailing, scrollViewWidth == nil ? MainWindow.scrollBarRoom : 0)
            .frame(width: scrollViewWidth.map { max(0, $0 - MainWindow.scrollBarRoom) }, alignment: .leading)
    }
}
