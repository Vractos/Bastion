import Foundation

/// A file operation of an update that failed (`UpdateFiles`). Its text goes to the daemon's
/// log only; it names a path inside the install or the staging folder, never anything from
/// the user's lists.
public struct UpdateFileError: Error, Equatable, CustomStringConvertible {
    public let operation: String
    public let path: String
    /// The `errno` of a failed system call, or `nil` when no system call failed.
    public let code: Int32?

    public init(_ operation: String, _ path: String, code: Int32? = nil) {
        self.operation = operation
        self.path = path
        self.code = code
    }

    public var description: String {
        guard let code else {
            return "\(operation) \(path)"
        }
        return "\(operation) \(path): \(String(cString: strerror(code)))"
    }
}
