import AppKit
import BastionCore
import Observation

/// Which of the browsers Bastion knows of are on this Mac, installed or running, so the
/// System column of Settings and onboarding's Browser access step list only those.
///
/// Gotcha: it looks only while one of those is on screen (`startWatching`), and then again
/// only when a known browser starts or quits. Nothing here runs once a second, and nothing
/// here sends a browser an Apple Event: Launch Services and `NSWorkspace` answer.
@Observable
final class BrowserPresence {
    /// The bundle identifiers of the known browsers that are installed or running.
    private(set) var presentBundleIdentifiers: Set<String> = []

    /// `true` for the preview renderer's fixed answer, which never looks.
    private let isFixed: Bool
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    /// How many screens are watching now (`startWatching` less `stopWatching`).
    @ObservationIgnored private var watcherCount = 0

    init() {
        isFixed = false
    }

    #if DEBUG
        /// A presence that never looks and shows these bundle identifiers as present, for the
        /// preview renderer (`Bastion/Previews`).
        init(previewPresent: Set<String>) {
            isFixed = true
            presentBundleIdentifiers = previewPresent
        }
    #endif

    /// Every bundle identifier this looks for: the browsers the watcher reads and the ones
    /// it cannot.
    private static let knownBundleIdentifiers: Set<String> = Set(
        ScriptableBrowser.all.map(\.bundleIdentifier) + UnreadableBrowser.all.flatMap(\.bundleIdentifiers)
    )

    func isPresent(_ bundleIdentifier: String) -> Bool {
        presentBundleIdentifiers.contains(bundleIdentifier)
    }

    /// The browsers the watcher reads that are installed or running, in the order Settings
    /// lists them.
    var presentScriptableBrowsers: [ScriptableBrowser] {
        ScriptableBrowser.all.filter { isPresent($0.bundleIdentifier) }
    }

    /// Looks now, and again whenever a known browser starts or quits, until every caller has
    /// called `stopWatching`.
    ///
    /// Gotcha: counted, because one presence is shared. Onboarding and Settings can be on
    /// screen together, and without the count either one leaving stopped the other's
    /// watching. Each call must be paired with one `stopWatching`.
    func startWatching() {
        guard !isFixed else {
            return
        }
        watcherCount += 1
        guard observers.isEmpty else {
            return
        }
        refresh()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let bundleIdentifier = application?.bundleIdentifier
                // Gotcha: `queue: .main` runs this on the main thread, but the compiler
                // cannot know that from the closure's type.
                MainActor.assumeIsolated {
                    guard let bundleIdentifier, BrowserPresence.knownBundleIdentifiers.contains(bundleIdentifier) else {
                        return
                    }
                    self?.refresh()
                }
            }
            observers.append(observer)
        }
    }

    /// One caller stops watching; the looking stops once the last one has.
    func stopWatching() {
        guard watcherCount > 0 else {
            return
        }
        watcherCount -= 1
        guard watcherCount == 0 else {
            return
        }
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
        }
        observers = []
    }

    /// Gotcha: a browser that is running but not installed where Launch Services looks (a
    /// copy started from a disk image) still counts, by its running process.
    private func refresh() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        presentBundleIdentifiers = BrowserPresence.knownBundleIdentifiers.filter { bundleIdentifier in
            running.contains(bundleIdentifier)
                || NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
        }
    }
}
