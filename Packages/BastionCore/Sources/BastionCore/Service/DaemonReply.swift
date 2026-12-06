/// The daemon's answer to a `DaemonRequest`.
public enum DaemonReply: Sendable, Codable, Equatable {
    /// The request was carried out (or was `.status`). Always carries the fresh snapshot, so
    /// the app never has to ask twice, and whether it could be saved and enforced.
    case status(snapshot: StatusSnapshot, health: DaemonHealth)
    /// The request was understood and refused; nothing changed.
    case refused(error: PolicyError)
    /// The daemon cannot serve requests right now, for example because its saved state is
    /// unreadable. What was blocked stays blocked.
    case unavailable(reason: String)
    /// The bytes received were not a `DaemonRequest` this daemon understands.
    case malformedRequest
}
