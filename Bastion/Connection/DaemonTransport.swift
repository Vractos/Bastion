import BastionCore

/// The one call the app makes to reach the daemon: send a request, get the reply with the
/// number it was sent under (`ReplyOrder`). `DaemonClient` is the real transport; the preview
/// renderer's `FixedAnswerTransport` answers with a fixed snapshot and never leaves the
/// process.
///
/// Gotcha: `AnyObject`, because `DaemonConnection` tells an answer from a transport it has
/// since replaced by the transport's identity. `nonisolated`, because the app's code is on
/// the main actor by default, and `DaemonClient`, an actor, could not conform to a
/// main-actor protocol.
nonisolated protocol DaemonTransport: AnyObject, Sendable {
    /// `DaemonClient.sendNumbered(_:timeout:)`: gives up with `.timedOut` after `timeout`.
    func sendNumbered(_ request: DaemonRequest, timeout: Duration) async throws(DaemonClientError) -> NumberedReply
}
