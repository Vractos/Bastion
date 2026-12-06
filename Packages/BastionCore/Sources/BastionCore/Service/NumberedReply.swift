/// A daemon reply together with the number its request was sent under
/// (`DaemonClient.sendNumbered`).
///
/// Gotcha: the numbers count up in the order one `DaemonClient` sent its requests, and the
/// daemon answers them in that order. They start again at zero with every new client, so
/// they only compare replies that came through the same one.
public struct NumberedReply: Sendable, Equatable {
    public let requestNumber: UInt64
    public let reply: DaemonReply

    public init(requestNumber: UInt64, reply: DaemonReply) {
        self.requestNumber = requestNumber
        self.reply = reply
    }
}
