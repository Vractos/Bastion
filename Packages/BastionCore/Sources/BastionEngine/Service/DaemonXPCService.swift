import BastionCore
import Foundation
import Synchronization

/// The object behind every XPC connection to the daemon (`DaemonXPCConnection`). It only
/// translates: bytes to `DaemonRequest`, the coordinator's answer back to bytes, and a
/// connection's end to `BlockingCoordinator.clientLeft(_:)`. What a client's leaving means
/// is decided there.
///
/// Gotcha: not itself exported over XPC, so it does not conform to `DaemonXPC`. Each
/// connection gets a `DaemonXPCConnection`, which numbers its requests; `handle(_:reply:)`
/// here takes requests that belong to no connection, which only tests send.
public final class DaemonXPCService: NSObject, Sendable {
    private enum Job {
        /// `client` is `nil` for a request that came through no connection (tests).
        case request(Data, client: UInt64?, reply: @Sendable (Data) -> Void)
        case clientLeft(UInt64)
    }

    private let jobs: AsyncStream<Job>.Continuation
    private let nextClientNumber = Atomic<UInt64>(0)

    /// - Parameter reportMalformedRequest: called with the reason when a request is refused
    ///   as malformed, once until a request from the same client decodes again, so an older
    ///   app polling every second is logged once and not every second, even while a current
    ///   app is connected too (another login session). The reason names what failed and
    ///   where, never the values (`BastionJSON.reason(for:)`). Must not block.
    ///
    /// Gotcha: requests go through one queue that a single task drains. Starting a task per
    /// request looks equivalent but lets them overtake each other, so "end early" followed by
    /// "keep session" could be applied in the opposite order. A client leaving goes through
    /// the same queue, after every request it sent.
    public init(
        coordinator: BlockingCoordinator,
        reportMalformedRequest: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        let (stream, continuation) = AsyncStream.makeStream(of: Job.self)
        jobs = continuation
        super.init()
        Task {
            // Per client: the reason of its latest malformed request, while no request of
            // that client since has decoded. `nil` is the key of requests through no
            // connection (tests).
            var reportedReasons: [UInt64?: String] = [:]
            for await job in stream {
                switch job {
                case .request(let data, let client, let reply):
                    let answer: DaemonReply
                    switch DaemonXPCService.decode(data) {
                    case .success(let request):
                        reportedReasons[client] = nil
                        answer = if let client {
                            await coordinator.handle(request, fromClient: client)
                        } else {
                            await coordinator.handle(request)
                        }
                    case .failure(let malformed):
                        if malformed.reason != reportedReasons[client] {
                            reportedReasons[client] = malformed.reason
                            reportMalformedRequest(malformed.reason)
                        }
                        answer = .malformedRequest
                    }
                    reply(DaemonXPCService.encode(answer))
                case .clientLeft(let client):
                    reportedReasons[client] = nil
                    await coordinator.clientLeft(client)
                }
            }
        }
    }

    deinit {
        jobs.finish()
    }

    /// The object to export to a new connection. Call `ended()` on it when the connection
    /// is invalidated.
    public func makeConnection() -> DaemonXPCConnection {
        let number = nextClientNumber.wrappingAdd(1, ordering: .relaxed).oldValue
        return DaemonXPCConnection(service: self, clientNumber: number)
    }

    /// A request that belongs to no connection, so its client is never seen leaving. Only
    /// for tests; the daemon's requests all come through a `DaemonXPCConnection`.
    package func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
        jobs.yield(.request(request, client: nil, reply: reply))
    }

    func handle(_ request: Data, fromClient client: UInt64, reply: @escaping @Sendable (Data) -> Void) {
        jobs.yield(.request(request, client: client, reply: reply))
    }

    func clientLeft(_ client: UInt64) {
        jobs.yield(.clientLeft(client))
    }

    /// Why a request was refused as malformed.
    private struct Malformed: Error {
        let reason: String
    }

    /// The request, or why it is malformed.
    private static func decode(_ request: Data) -> Result<DaemonRequest, Malformed> {
        // Refused before decoding: real requests are a few hundred bytes.
        guard request.count <= DaemonService.maximumRequestBytes else {
            return .failure(Malformed(reason: "larger than \(DaemonService.maximumRequestBytes) bytes"))
        }
        do {
            return .success(try BastionJSON.makeDecoder().decode(DaemonRequest.self, from: request))
        } catch {
            return .failure(Malformed(reason: BastionJSON.reason(for: error)))
        }
    }

    /// Gotcha: encoding a reply cannot fail for the values we send, but if it ever did, the
    /// client must still get an answer. Empty data fails to decode on its side, which it
    /// treats as an error, so the failure is visible there and nothing hangs.
    private static func encode(_ reply: DaemonReply) -> Data {
        do {
            return try BastionJSON.makeWireEncoder().encode(reply)
        } catch {
            return Data()
        }
    }
}
