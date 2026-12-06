import BastionCore
import Foundation
import Synchronization

/// Stands in for the daemon on an anonymous XPC listener, to see how `DaemonClient` copes
/// with a daemon that is slow, stuck or gone. It never looks at the request.
final class StubDaemon: NSObject, NSXPCListenerDelegate, DaemonXPC {
    enum Behaviour {
        /// Sends `StubDaemon.reply` after this many seconds.
        case answers(after: TimeInterval)
        /// Keeps the request and never answers it, like a stopped process.
        case neverAnswers
        /// Closes the connection instead of answering.
        case hangsUp
    }

    static let reply = DaemonReply.unavailable(reason: "stub")

    private let listener = NSXPCListener.anonymous()
    private let behaviour: Behaviour
    /// Gotcha: the reply blocks of `.neverAnswers` are kept. XPC reports a reply block that
    /// is thrown away as a failed message, which is an answer of a kind.
    private let unanswered = Mutex<[@Sendable (Data) -> Void]>([])

    init(_ behaviour: Behaviour) {
        self.behaviour = behaviour
        super.init()
        listener.delegate = self
        listener.resume()
    }

    var endpoint: NSXPCListenerEndpoint { listener.endpoint }

    func invalidate() {
        listener.invalidate()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        newConnection.exportedInterface = NSXPCInterface(with: DaemonXPC.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
        switch behaviour {
        case .answers(let delay):
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
                reply((try? BastionJSON.makeEncoder().encode(StubDaemon.reply)) ?? Data())
            }
        case .neverAnswers:
            unanswered.withLock { $0.append(reply) }
        case .hangsUp:
            NSXPCConnection.current()?.invalidate()
        }
    }
}
