/// What checking the signature of a new app or daemon found (`UpdateEffects.checkSignature`).
public enum CodeSignatureCheck: Sendable, Equatable {
    /// Validly signed, with nested code and every architecture, and it satisfies the
    /// requirement (our identifier, our team).
    case valid
    /// Unsigned, damaged, or signed as something else or by someone else.
    case notSatisfied
    /// Validly signed, but with the `get-task-allow` entitlement: a debuggable build, which any
    /// process of the user could attach to. Only Release builds are installed.
    case debuggable
}
