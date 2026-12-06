import BastionCore

/// What one row of the Browser access step shows on its right: the browser's Automation
/// consent as onboarding knows it, and whether macOS is asking about it right now.
enum BrowserAccessState: Equatable {
    /// Bastion may control the browser: an accent check and "Allowed".
    case allowed
    /// macOS's prompt is up (or the browser is starting so it can be asked): a spinner and
    /// "Waiting for macOS".
    case asking
    /// Not asked yet, not running, or not read yet: an "Allow" button.
    case askable
    /// The person said Don't Allow, or switched it off later: macOS will not ask again, so the
    /// row offers System Settings.
    case denied

    /// - Parameters:
    ///   - consent: The latest answer read for the browser, or `nil` before the first read.
    ///   - isAsking: Whether an `AutomationConsentChecker.ask` for it is on its way.
    init(consent: AutomationConsent?, isAsking: Bool) {
        if isAsking {
            self = .asking
            return
        }
        switch consent {
        case .allowed:
            self = .allowed
        case .denied:
            self = .denied
        case .notAsked, .notRunning, .unknown, nil:
            // Gotcha: a browser that is not running answers "not running" whatever the person
            // said before, so it may well be allowed already. Allow opens it hidden and asks;
            // if it was allowed, macOS answers at once without a prompt.
            self = .askable
        }
    }
}
