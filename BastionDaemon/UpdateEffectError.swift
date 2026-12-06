/// Why one of the daemon's update effects failed (`GitHubReleaseSource`, `SystemUpdateEffects`).
/// Only for the daemon's log: the app is told the short reason (`UpdateFailure`).
enum UpdateEffectError: Error, CustomStringConvertible {
    /// `UpdateSource` built no address; only a broken build could cause this.
    case noAddress
    case notHTTP
    /// Redirected to something other than HTTPS.
    case insecureAddress
    case status(Int)
    /// More bytes arrived, or were announced, than the release said.
    case tooLarge(limit: Int)
    /// A local archive for a rehearsal was asked for at another address than its own.
    case unexpectedAddress
    /// A tool the update runs (`ditto`) failed; the tool logged why.
    case toolFailed(String)

    var description: String {
        switch self {
        case .noAddress:
            "no address to fetch"
        case .notHTTP:
            "the answer was not HTTP"
        case .insecureAddress:
            "redirected to an address that is not HTTPS"
        case .status(let code):
            "HTTP status \(code)"
        case .tooLarge(let limit):
            "more than \(limit) bytes"
        case .unexpectedAddress:
            "asked for an address other than the rehearsal's archive"
        case .toolFailed(let tool):
            "\(tool) failed"
        }
    }
}
