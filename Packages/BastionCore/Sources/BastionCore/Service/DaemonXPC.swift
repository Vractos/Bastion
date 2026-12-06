import Foundation

/// The one message the daemon accepts over XPC: an encoded `DaemonRequest` in, an encoded
/// `DaemonReply` out, both as `BastionJSON`.
///
/// Gotcha: a single `Data` message on purpose. XPC can only carry Objective-C types, and
/// sending our own types as JSON keeps the request and reply enums exhaustive on both sides
/// instead of spreading them over many `@objc` methods.
@objc(BastionDaemonXPC)
public protocol DaemonXPC {
    func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}
