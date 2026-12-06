import BastionCore
import Foundation

/// What the daemon exports to one client connection: the shared `DaemonXPCService`, plus
/// the number that tells this connection's requests apart from the others', so the service
/// knows when the client that was measuring usage has gone (`ended`).
public final class DaemonXPCConnection: NSObject, DaemonXPC, Sendable {
    private let service: DaemonXPCService
    private let clientNumber: UInt64

    init(service: DaemonXPCService, clientNumber: UInt64) {
        self.service = service
        self.clientNumber = clientNumber
    }

    public func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
        service.handle(request, fromClient: clientNumber, reply: reply)
    }

    /// Called once the connection is invalidated: the client quit, crashed or let it go.
    public func ended() {
        service.clientLeft(clientNumber)
    }
}
