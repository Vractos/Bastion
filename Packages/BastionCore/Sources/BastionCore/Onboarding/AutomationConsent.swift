/// Whether Bastion may send Apple Events to a browser (System Settings › Privacy & Security ›
/// Automation), as `AEDeterminePermissionToAutomateTarget` answers.
///
/// Consent is per browser, never per site: macOS asks once for each one.
public enum AutomationConsent: Sendable, Equatable {
    case allowed
    /// macOS has not asked yet. Asking needs the browser to be running.
    case notAsked
    /// The person said Don't Allow, or switched it off later. macOS does not ask again; it is
    /// switched on in System Settings.
    case denied
    /// The browser is not running, so macOS cannot say.
    case notRunning
    /// Any other answer, with its number, for the log.
    case unknown(status: Int)

    /// `errAEEventWouldRequireUserConsent`: asking would show the prompt.
    public static let wouldAskStatus = -1744
    /// `procNotFound`: the target is not running.
    public static let notRunningStatus = -600

    /// The consent an `AEDeterminePermissionToAutomateTarget` status stands for.
    public init(status: Int) {
        switch status {
        case 0:
            self = .allowed
        case AutomationConsent.wouldAskStatus:
            self = .notAsked
        case BrowserLook.notPermittedErrorNumber:
            self = .denied
        case AutomationConsent.notRunningStatus:
            self = .notRunning
        default:
            self = .unknown(status: status)
        }
    }

    /// `true` when nothing more is asked of the person about this browser in onboarding:
    /// they answered, either way.
    public var isAnswered: Bool {
        switch self {
        case .allowed, .denied: true
        case .notAsked, .notRunning, .unknown: false
        }
    }
}
