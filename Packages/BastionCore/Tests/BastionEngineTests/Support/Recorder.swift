import Synchronization

/// Collects what a `@Sendable` callback was called with, so a test can check it afterwards.
final class Recorder<Value: Sendable>: Sendable {
    private let recorded = Mutex<[Value]>([])

    func record(_ value: Value) {
        recorded.withLock { $0.append(value) }
    }

    var values: [Value] {
        recorded.withLock { $0 }
    }
}
