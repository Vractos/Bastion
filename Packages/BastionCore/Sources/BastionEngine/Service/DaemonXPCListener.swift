import BastionCore
import Foundation

/// Accepts XPC connections and hands each one the service. The underlying listener is passed
/// in: the daemon gives it its Mach service, tests give it an anonymous one.
public final class DaemonXPCListener: NSObject, NSXPCListenerDelegate {
    private let listener: NSXPCListener
    private let service: DaemonXPCService

    /// - Parameter clientCodeSigningRequirement: connections from processes that do not meet
    ///   it are rejected before this delegate is even asked.
    public convenience init(
        listener: NSXPCListener, service: DaemonXPCService, clientCodeSigningRequirement: String
    ) {
        self.init(
            listener: listener, service: service, optionalClientCodeSigningRequirement: clientCodeSigningRequirement
        )
    }

    /// The same, with no requirement at all when `optionalClientCodeSigningRequirement` is
    /// `nil`. Only for tests, whose runner is not signed as the app.
    package init(
        listener: NSXPCListener, service: DaemonXPCService, optionalClientCodeSigningRequirement: String?
    ) {
        self.listener = listener
        self.service = service
        super.init()
        if let optionalClientCodeSigningRequirement {
            listener.setConnectionCodeSigningRequirement(optionalClientCodeSigningRequirement)
        }
        listener.delegate = self
    }

    /// Where a client in the same process tree can connect (anonymous listeners only).
    public var endpoint: NSXPCListenerEndpoint { listener.endpoint }

    public func resume() {
        listener.resume()
    }

    public func invalidate() {
        listener.invalidate()
    }

    /// Gotcha: the invalidation handler is how the daemon learns that the app quit or
    /// crashed. XPC invalidates a connection the moment the process at the other end goes
    /// away, long before the daemon's silence allowance runs out.
    public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        let connection = service.makeConnection()
        newConnection.exportedInterface = NSXPCInterface(with: DaemonXPC.self)
        newConnection.exportedObject = connection
        newConnection.invalidationHandler = {
            connection.ended()
        }
        newConnection.resume()
        return true
    }
}
