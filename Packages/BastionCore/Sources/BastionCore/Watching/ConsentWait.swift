/// Why a running browser's tabs are not read while its consent is not answered, for the
/// problem Settings shows.
public enum ConsentWait: Sendable, Equatable {
    /// macOS is asking the person.
    case asking
    /// Onboarding holds the browser back until its Browser step has asked.
    case held
    /// macOS has not answered yet, or answered something Bastion does not know, with this
    /// number. Usually over in a moment, so it is worth a message only after a while
    /// (`ConsentPatience`).
    case unanswered(status: Int?)

    /// - Parameters:
    ///   - consent: The latest answer known for the browser, `nil` before the first check.
    ///   - isAsking: Whether a question about it is on its way.
    ///   - isHeld: Whether onboarding holds it back until its Browser step has asked.
    public init(consent: AutomationConsent?, isAsking: Bool, isHeld: Bool) {
        if isAsking {
            self = .asking
            return
        }
        switch consent {
        case .notAsked where isHeld:
            self = .held
        case .unknown(let status):
            self = .unanswered(status: status)
        case .allowed, .denied, .notAsked, .notRunning, nil:
            self = .unanswered(status: nil)
        }
    }
}
