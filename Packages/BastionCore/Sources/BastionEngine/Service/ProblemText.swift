import Foundation

/// Turns an error into text for a `CoordinatorProblem`.
enum ProblemText {
    /// Gotcha: the text must be the same every time the same thing goes wrong, because
    /// problems are compared to report each one once. Foundation's errors print a memory
    /// address in their description (`NSUnderlyingError=0x…`), which differs on every
    /// attempt, so for those only the domain, code and message are used.
    static func describing(_ error: any Error) -> String {
        let bridged = error as NSError
        guard bridged.domain.hasPrefix("NS") else {
            return "\(error)"
        }
        return "\(bridged.domain) \(bridged.code): \(bridged.localizedDescription)"
    }
}
