import SwiftUI

/// A 1 pt rule in the border colour (`bastionBorder`), across a row or down the edge of a
/// column.
///
/// Gotcha: not `Divider`, which draws the system's separator colour.
struct Hairline: View {
    var axis = Axis.horizontal

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            // Gotcha: `bastionBorder` already turns stronger when AppKit resolves it in a
            // high-contrast appearance. Reading SwiftUI's own setting as well keeps the
            // hairlines strong wherever SwiftUI resolves the colour without that appearance.
            .fill(contrast == .increased ? Color.bastionBorderStrong : Color.bastionBorder)
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
    }
}
