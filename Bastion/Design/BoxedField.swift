import SwiftUI

extension View {
    /// The text box around a plain text field: 32 pt high, the raised surface colour,
    /// a hairline edge and 8 pt corners.
    func boxedField() -> some View {
        textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Color.bastionText)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .surfaceBox()
    }

    /// A box raised off the window: the surface colour, 8 pt corners and a hairline edge.
    func surfaceBox() -> some View {
        background(Color.bastionSurface, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.bastionBorder))
    }
}
