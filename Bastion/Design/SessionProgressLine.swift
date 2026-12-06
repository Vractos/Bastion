import SwiftUI

/// The thin line under a countdown that fills with the accent as the session passes.
struct SessionProgressLine: View {
    /// How much has passed, from 0 to 1.
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(Color.bastionBorder)
            .frame(height: 2)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(.bastionAccent)
                        .frame(width: (geometry.size.width * fraction).rounded())
                }
            }
            .accessibilityHidden(true)
    }
}
