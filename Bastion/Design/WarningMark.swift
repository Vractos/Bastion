import SwiftUI

/// The warning sign by something that needs attention: the system's symbol, in the text
/// colour, since the accent is not for problems. Frame and accessibility are the caller's.
struct WarningMark: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.bastionText)
    }
}
