/// Why a request sent through `DaemonClient` got no usable answer. A refusal is not one of
/// these: it is an answer (`DaemonReply.refused`).
public enum DaemonClientError: Error, Sendable, Equatable {
    /// The connection failed or was refused: the daemon is not running, or the other end did
    /// not pass the code-signing check.
    case connectionFailed(String)
    /// No answer and no failure arrived in the time allowed, for example because the daemon
    /// is stopped or stuck. The request may still be carried out later.
    case timedOut
    /// The request could not be encoded, or the answer was not a `DaemonReply`. The reason
    /// says what failed and where, without the values (`BastionJSON.reason(for:)`), so it
    /// can be logged.
    case undecodable(reason: String)

    /// `true` when the connection itself is in doubt, so the next request should go through a
    /// new `DaemonClient`. An unreadable answer still arrived over a working connection.
    public var callsForNewConnection: Bool {
        switch self {
        case .connectionFailed, .timedOut: true
        case .undecodable: false
        }
    }
}
