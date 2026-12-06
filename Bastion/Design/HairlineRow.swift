import SwiftUI

/// A row of a ruled list (limits, schedules): a hairline above the content and, for the last
/// row, one under it too.
///
/// Gotcha: the hairlines are rows of their own, not overlays. A row is a 1 pt
/// border above 18 pt of padding, so rows are 75 pt apart; drawn over the padding they
/// were 74 apart and every row sat one point higher than intended.
struct HairlineRow<Content: View>: View {
    /// The last row also closes the list with a hairline under it.
    private let isLast: Bool
    private let content: Content

    init(isLast: Bool, @ViewBuilder content: () -> Content) {
        self.isLast = isLast
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            content
                .padding(.vertical, 18)
            if isLast {
                Hairline()
            }
        }
    }
}
