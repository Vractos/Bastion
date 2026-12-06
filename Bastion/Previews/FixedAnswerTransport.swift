#if DEBUG
    import BastionCore

    /// The preview renderer's daemon: answers every request with the scene's snapshot and
    /// never leaves the process. The preview model never polls and the renderer clicks
    /// nothing, so in the renderer nothing asks; in the Xcode canvas a button gets the same
    /// snapshot back and changes nothing.
    actor FixedAnswerTransport: DaemonTransport {
        private let reply: DaemonReply
        private var nextRequestNumber: UInt64 = 0

        init(snapshot: StatusSnapshot, health: DaemonHealth) {
            reply = .status(snapshot: snapshot, health: health)
        }

        func sendNumbered(
            _ request: DaemonRequest, timeout: Duration
        ) async throws(DaemonClientError) -> NumberedReply {
            let number = nextRequestNumber
            nextRequestNumber += 1
            return NumberedReply(requestNumber: number, reply: reply)
        }
    }
#endif
