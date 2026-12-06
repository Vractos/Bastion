import SwiftUI

extension View {
    /// Lays a view out as the quiet column on the right of a screen, as on
    /// Now and Settings: 240 pt wide and as tall as the screen, a hairline down its leading
    /// edge, and its content 32 pt inside that line and 4 pt down.
    func statusColumn() -> some View {
        // 33: the 1 pt hairline is laid over the column, and the content starts 32 pt after it.
        padding(.leading, 33)
            .padding(.top, 4)
            .frame(width: 240, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .leading) { Hairline(axis: .vertical) }
    }
}
