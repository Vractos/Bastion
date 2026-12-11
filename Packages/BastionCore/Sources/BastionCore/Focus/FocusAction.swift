/// What Bastion asks macOS Focus to do, through the helper shortcut
/// (`FocusShortcutRunner` in the app). There is no public API for an app to turn a Focus on
/// or off, so a shortcut the person made does it.
public enum FocusAction: Sendable, Equatable {
    case turnOn(focusName: String)
    case turnOff(focusName: String)

    /// The text the helper shortcut gets as its input: `Work on`, `Work off`. The shortcut
    /// branches on it.
    public var shortcutInput: String {
        switch self {
        case .turnOn(let focusName): "\(focusName) on"
        case .turnOff(let focusName): "\(focusName) off"
        }
    }
}
