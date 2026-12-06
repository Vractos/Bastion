import BastionCore
import SwiftUI

/// What kind of session is running, above its countdown. Only a Locked session gets the
/// accent and the padlock: it is the state that cannot be undone.
struct SessionKindLabel: View {
    enum Size {
        /// On the Now screen: a 14 pt icon box, 8 pt before the text.
        case window
        /// In the menu bar panel: a 12 pt icon box, 6 pt before the text.
        case panel
    }

    let strictness: SessionStrictness
    let size: Size

    var body: some View {
        HStack(alignment: .center, spacing: size == .window ? 8 : 6) {
            switch strictness {
            case .locked:
                LineIcon(size == .window ? .padlock : .smallPadlock)
                    .sized()
                    .foregroundStyle(.bastionAccent)
                SectionLabel("Locked session", emphasis: .sessionState)
            case .normal:
                SectionLabel("Focus session")
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
