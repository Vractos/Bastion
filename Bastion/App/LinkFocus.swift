import AppKit

/// Gives focus back to the app a bastion:// link took it from. The links are followed in a
/// browser, and the person stays there.
///
/// Gotcha: macOS brings an app forward whenever it hands it a link, whatever the app then
/// does, and any web page can send one. The activation arrives before the link
/// (`AppDelegate`), so it is told from the person's own by its age, and an app that was in
/// front already is left there.
final class LinkFocus {
    /// How long after Bastion came to the front a link still counts as what brought it.
    private static let activationAge = Duration.seconds(1)

    /// The app in front before Bastion, among those seen since the app started.
    private var previousApplication: NSRunningApplication?
    /// When Bastion last came to the front.
    private var activation: ContinuousClock.Instant?

    /// Starts following which app is in front, for as long as the app runs.
    func start() {
        noteFront(NSWorkspace.shared.frontmostApplication)
        _ = NSWorkspace.shared.observeActivations { [weak self] application in
            self?.noteFront(application)
        }
    }

    /// Bastion came to the front.
    func didBecomeActive() {
        activation = .now
    }

    /// The app to give focus back to after a link that arrived now, or `nil` when Bastion was
    /// in front before the link.
    func applicationBeforeLink() -> NSRunningApplication? {
        guard let activation, ContinuousClock.now - activation <= LinkFocus.activationAge else {
            return nil
        }
        return previousApplication
    }

    /// Gives focus back to `application`, unless the person has moved on meanwhile.
    static func giveBack(to application: NSRunningApplication?) {
        guard let application, NSApplication.shared.isActive, !application.isTerminated else {
            return
        }
        NSApplication.shared.yieldActivation(to: application)
        application.activate()
    }

    private func noteFront(_ application: NSRunningApplication?) {
        guard let application, application != .current else {
            return
        }
        previousApplication = application
    }
}
