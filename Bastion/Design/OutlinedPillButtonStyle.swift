import SwiftUI

/// A quiet action that sits flat on the window, such as "Cancel" next to a pending change
/// and "End early…" under a running session: a capsule outline with no fill and no
/// glass.
struct OutlinedPillButtonStyle: ButtonStyle {
    enum Size {
        /// 26 pt high with a caption label, inside a 44 pt row: onboarding's "Allow" and
        /// "Open System Settings".
        case compact
        /// 28 pt high with a caption label, inside a row.
        case small
        /// 32 pt high with a body label in the secondary colour, on its own under the
        /// countdown.
        case regular
        /// 40 pt high with a body label, as tall as the primary button it stands in for:
        /// onboarding's "Continue anyway".
        case large
    }

    /// A fixed width, or `nil` to fit the label with the size's inset on each side.
    var width: CGFloat?
    var size = Size.small

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typeScale(typeScale, weight: .medium)
            .foregroundStyle(size == .regular ? Color.bastionTextSecondary : Color.bastionText)
            .lineLimit(1)
            .padding(.horizontal, width == nil ? inset : 0)
            .frame(width: width, height: height)
            .background(configuration.isPressed ? Color.bastionSurface : Color.clear, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.bastionBorder, lineWidth: 1))
            .contentShape(.capsule)
    }

    private var typeScale: TypeScale {
        switch size {
        case .compact, .small: .caption
        case .regular, .large: .body
        }
    }

    private var height: CGFloat {
        switch size {
        case .compact: 26
        case .small: 28
        case .regular: 32
        case .large: 40
        }
    }

    /// From the edge of the pill to the label, the 1 pt outline included.
    private var inset: CGFloat {
        switch size {
        case .compact: 13
        case .small: 12
        case .regular: 15
        case .large: 23
        }
    }
}
