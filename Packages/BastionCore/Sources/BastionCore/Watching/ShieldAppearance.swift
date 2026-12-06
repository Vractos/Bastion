/// How the shield page looks, as the user set it up in Settings: its accent, and the
/// sentence at its foot. Neither changes what is blocked or why.
public struct ShieldAppearance: Sendable, Equatable {
    public let accent: AccentPreset
    /// `nil` when the user chose None, or left their own text empty.
    public let message: ShieldMessage?

    public init(accent: AccentPreset, message: ShieldMessage?) {
        self.accent = accent
        self.message = message
    }
}
