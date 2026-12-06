import Foundation

/// The app's end of the connection to the daemon: sends a `DaemonRequest`, returns the
/// `DaemonReply`. An actor, so the connection is used from one place at a time.
///
/// Gotcha: a client does not recover from a connection that was invalidated (the daemon was
/// replaced, or its service name went away). Every later `send` then fails; the owner makes a
/// new client, see `DaemonClientError.callsForNewConnection`.
public actor DaemonClient {
    package static let closedMessage = "The connection to the background service was closed."

    private typealias Answer = Result<Data, DaemonClientError>
    private typealias Waiter = (continuation: CheckedContinuation<Answer, Never>, timeLimit: Task<Void, Never>)

    /// How long `send` waits for the daemon unless told otherwise. The daemon answers in
    /// milliseconds, so this long without an answer means it is not going to come.
    public static let defaultTimeout = Duration.seconds(3)

    private let connection: NSXPCConnection
    /// The requests still waiting for an answer, by the number they were sent under.
    private var waiters: [UInt64: Waiter] = [:]
    private var nextRequestNumber: UInt64 = 0
    private var isWatchingConnection = false
    private var isInvalidated = false

    public enum Target: Sendable {
        /// The root daemon in the system launchd domain.
        case installed
        /// A development daemon in the user's own launchd domain.
        case development
    }

    /// Connects to a daemon and requires the other end to be our signed daemon binary.
    public init(target: Target) {
        let connection = switch target {
        case .installed:
            NSXPCConnection(machServiceName: DaemonService.machServiceName, options: .privileged)
        case .development:
            NSXPCConnection(machServiceName: DaemonService.developmentMachServiceName, options: [])
        }
        self.init(connection: connection, codeSigningRequirement: DaemonService.daemonCodeSigningRequirement)
    }

    /// Connects to a listener in the same process tree. Only for tests: by default it asks
    /// nothing of the other end's signature.
    package init(listenerEndpoint: sending NSXPCListenerEndpoint, codeSigningRequirement: String? = nil) {
        self.init(
            connection: NSXPCConnection(listenerEndpoint: listenerEndpoint),
            codeSigningRequirement: codeSigningRequirement
        )
    }

    private init(connection: sending NSXPCConnection, codeSigningRequirement: String?) {
        connection.remoteObjectInterface = NSXPCInterface(with: DaemonXPC.self)
        if let codeSigningRequirement {
            connection.setCodeSigningRequirement(codeSigningRequirement)
        }
        connection.resume()
        self.connection = connection
    }

    /// Isolated, because the connection is not `Sendable` and may only be touched on the actor.
    isolated deinit {
        connection.invalidate()
    }

    /// The reply alone, for the tests; the app sends with `sendNumbered`.
    ///
    /// - Parameter timeout: how long to wait for the answer before throwing `.timedOut`.
    package func send(
        _ request: DaemonRequest, timeout: Duration = DaemonClient.defaultTimeout
    ) async throws(DaemonClientError) -> DaemonReply {
        try await sendNumbered(request, timeout: timeout).reply
    }

    /// Sends one request and says, with the reply, in which order it was sent, so a caller
    /// with several requests in flight can tell which answer is the newest (`ReplyOrder`).
    public func sendNumbered(
        _ request: DaemonRequest, timeout: Duration = DaemonClient.defaultTimeout
    ) async throws(DaemonClientError) -> NumberedReply {
        let payload: Data
        do {
            payload = try BastionJSON.makeWireEncoder().encode(request)
        } catch {
            throw .undecodable(reason: "request: \(BastionJSON.reason(for: error))")
        }
        let (number, answer) = try await roundTrip(payload, timeout: timeout)
        do {
            let reply = try BastionJSON.makeDecoder().decode(DaemonReply.self, from: answer)
            return NumberedReply(requestNumber: number, reply: reply)
        } catch {
            throw .undecodable(reason: "answer: \(BastionJSON.reason(for: error))")
        }
    }

    private func roundTrip(
        _ payload: Data, timeout: Duration
    ) async throws(DaemonClientError) -> (number: UInt64, answer: Data) {
        guard !isInvalidated else {
            throw .connectionFailed(DaemonClient.closedMessage)
        }
        watchConnection()
        let number = nextRequestNumber
        nextRequestNumber += 1
        let answer: Answer = await withCheckedContinuation { continuation in
            waiters[number] = (continuation, timeLimit(for: number, of: timeout))
            transmit(payload, as: number)
        }
        return (number, try answer.get())
    }

    /// Gotcha: XPC calls exactly one of the two closures for a message that expects a reply,
    /// but the time limit can be a third to answer, and XPC may call its one long after. So
    /// none of them resumes the continuation itself: all go through `finish`, which hands a
    /// request's continuation out once.
    ///
    /// Gotcha: the error handler is marked `@Sendable` by hand. Foundation does not declare it
    /// so, and a closure written inside an actor is otherwise taken to run on that actor,
    /// while XPC calls this one on a queue of its own. Swift 6 checks that at run time and
    /// stops the process. The invalidation handler in `watchConnection` follows the same rule.
    private func transmit(_ payload: Data, as number: UInt64) {
        let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable error in
            let failure = DaemonClientError.connectionFailed(error.localizedDescription)
            Task { await self.finish(number, with: .failure(failure)) }
        }
        guard let daemon = proxy as? any DaemonXPC else {
            finish(number, with: .failure(.connectionFailed("The connection has no background service interface.")))
            return
        }
        daemon.handle(payload) { answer in
            Task { await self.finish(number, with: .success(answer)) }
        }
    }

    private func timeLimit(for number: UInt64, of timeout: Duration) -> Task<Void, Never> {
        Task {
            do {
                try await Task.sleep(for: timeout)
            } catch {
                // Cancelled: the answer came first.
                return
            }
            finish(number, with: .failure(.timedOut))
        }
    }

    /// Answers a waiting request. Does nothing for one that was already answered, which is
    /// what makes a late reply after a timeout harmless.
    private func finish(_ number: UInt64, with answer: Answer) {
        guard let waiter = waiters.removeValue(forKey: number) else {
            return
        }
        waiter.timeLimit.cancel()
        waiter.continuation.resume(returning: answer)
    }

    /// Gotcha: set with the first request, not in `init`. The handler needs `self`, and an
    /// actor's initialiser cannot hand `self` out while it still sets up the connection.
    ///
    /// Gotcha: `@Sendable` for the reason given at `transmit`; Foundation does not declare
    /// this handler so either. Without the mark it is safe only while it captures `self`
    /// weakly, because a closure that does not capture the actor itself is not taken as
    /// isolated to it. A strong capture, a common tidy-up, would then stop the process the
    /// moment the daemon is replaced.
    ///
    /// There is no interruption handler on purpose. When the daemon exits, XPC fails every
    /// request in flight through its own error handler, and the same connection reaches the
    /// restarted daemon with the next request. Only an invalidated connection is dead for good.
    private func watchConnection() {
        guard !isWatchingConnection else {
            return
        }
        isWatchingConnection = true
        connection.invalidationHandler = { @Sendable [weak self] in
            Task { await self?.connectionWasInvalidated() }
        }
    }

    private func connectionWasInvalidated() {
        isInvalidated = true
        for number in waiters.keys {
            finish(number, with: .failure(.connectionFailed(DaemonClient.closedMessage)))
        }
    }
}
