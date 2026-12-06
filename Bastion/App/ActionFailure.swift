import BastionCore
import BastionWording

/// Why something the person asked for did not happen. Shown where they asked: the main
/// window's "Not possible" alert, or the caption of the menu bar panel.
enum ActionFailure {
    /// The daemon understood the request and refused it.
    case refused(PolicyError)
    /// The request got no usable answer: the daemon cannot be reached, did not answer in
    /// time, or is not serving requests.
    case unanswered(explanation: String)

    var message: String {
        switch self {
        case .refused(let error): error.message
        case .unanswered(let explanation): explanation
        }
    }
}
