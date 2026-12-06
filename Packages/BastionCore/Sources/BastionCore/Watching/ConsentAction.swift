/// What the tab watcher does about a running browser before it sends it any Apple Event:
/// read its tabs, or first find out, or ask, whether Bastion may control it.
///
/// Gotcha: the watcher reads tabs on the main thread (`NSAppleScript`), and the first Apple
/// Event to a browser nobody was asked about puts macOS's Automation prompt up and waits for
/// the person's answer. The app would stop answering the daemon meanwhile, and the daemon
/// restarts an app that is silent for 15 seconds. So the question is always asked apart from
/// the reading, off the main thread, and the tabs are read only once it is answered.
public enum ConsentAction: Sendable, Equatable {
    /// Consent is answered, either way: read the tabs. A browser the person did not allow
    /// answers the script at once with "not permitted", without a prompt.
    case read
    /// Nothing is known yet: find out without asking.
    case check
    /// macOS has not asked yet: ask now, off the main thread.
    case ask
    /// A check or a question is on its way, or onboarding holds the browser back until its
    /// Browser step has asked in context.
    case wait

    /// - Parameters:
    ///   - consent: The latest answer known for the browser, `nil` before the first check.
    ///   - isInFlight: Whether a check or a question about it is on its way.
    ///   - isHeld: Whether onboarding holds it back until its Browser step has asked.
    ///   - isAnythingBlocked: Whether anything is blocked now (`ActiveBlocks.isEmpty`).
    ///
    /// Gotcha: a hold only lasts while nothing is blocked. Until the browser's tabs are read
    /// none of them is sent to the shield, and Safari can ignore the hosts file, so a held
    /// browser would block nothing at all. Once something is blocked the browser is asked at
    /// once, even out of context: blocking comes first.
    public init(consent: AutomationConsent?, isInFlight: Bool, isHeld: Bool, isAnythingBlocked: Bool) {
        switch consent {
        case .allowed, .denied:
            // A check on its way (onboarding reads again whenever Bastion comes to the
            // front) does not stop the reading: the answer stands until it says otherwise.
            self = .read
        case .notAsked:
            self = isInFlight || (isHeld && !isAnythingBlocked) ? .wait : .ask
        case .notRunning, .unknown, nil:
            // "Not running" comes from a browser that was not running when it was checked,
            // or one still on its way in; any other answer is not consent. Checked again,
            // never read on a guess.
            self = isInFlight ? .wait : .check
        }
    }
}
