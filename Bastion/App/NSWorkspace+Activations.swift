import AppKit

extension NSWorkspace {
    /// Calls `handler` whenever an application comes to the front, Bastion included, until
    /// the returned observer is removed from `notificationCenter`.
    func observeActivations(
        _ handler: @escaping @MainActor (NSRunningApplication?) -> Void
    ) -> any NSObjectProtocol {
        notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            // Gotcha: `queue: .main` runs this on the main thread, but the compiler cannot
            // know that from the closure's type.
            MainActor.assumeIsolated {
                handler(application)
            }
        }
    }
}
