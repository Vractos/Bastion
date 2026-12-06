import SwiftUI

/// How much of a daily budget is used, as a thin line that fills from the left. It stays
/// quiet when full: a used-up limit is said in words beside it, not in a colour.
struct UsageBar: View {
    /// How much is used, from 0 to 1.
    let fraction: Double
    var height: CGFloat = 4

    var body: some View {
        Capsule()
            .fill(Color.bastionBorder)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    if fraction > 0 {
                        Capsule()
                            .fill(Color.bastionTextSecondary)
                            // Never narrower than it is high, so the first minutes show as a dot.
                            .frame(width: max(height, (geometry.size.width * fraction).rounded()))
                    }
                }
            }
            .accessibilityHidden(true)
    }
}
