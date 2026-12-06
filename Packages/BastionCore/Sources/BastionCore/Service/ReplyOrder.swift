/// Keeps an older status snapshot from replacing a newer one.
///
/// Gotcha: the daemon answers in order, but each answer reaches the app through a task of
/// its own, and two tasks are not guaranteed to run in the order they were started. A poll
/// sent just before a change could then be applied after the change's answer, and for a
/// moment show the site the change blocked as open again. The request numbers of one
/// `DaemonClient` are in send order, so the newest answer is the one with the highest
/// number. Start a new `ReplyOrder` with every new client, whose numbers start again.
public struct ReplyOrder: Sendable {
    private var newestNumber: UInt64?

    public init() {}

    /// `true` when `reply` answers a request sent after every one admitted so far, which
    /// makes it the newest. An older one is `false` and changes nothing.
    public mutating func admits(_ reply: NumberedReply) -> Bool {
        if let newestNumber, reply.requestNumber <= newestNumber {
            return false
        }
        newestNumber = reply.requestNumber
        return true
    }
}
