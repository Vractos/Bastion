import AppKit
import BastionCore
import CoreServices
import Foundation
import OSLog

/// Asks macOS whether Bastion may send Apple Events to a browser (System Settings › Privacy &
/// Security › Automation), and asks the person, for onboarding's Browser step and for the tab watcher.
///
/// Nothing here reads a tab: the question is about the browser, never a site. What the answer
/// means is `AutomationConsent`, in the package.
enum AutomationConsentChecker {
    /// How long Allow waits for a browser to finish launching and to take Apple Events.
    private static let launchPatience = Duration.seconds(10)
    /// How often `ask` looks again while it waits for the browser.
    private static let launchCheckInterval = Duration.milliseconds(100)

    /// `AEDeterminePermissionToAutomateTarget` for the app with this bundle identifier, off the
    /// main actor (it waits for the person while macOS's prompt is up).
    ///
    /// With `askingIfNeeded` false it only says where things stand, and never shows a prompt.
    ///
    /// Gotcha: `@concurrent` and `nonisolated`, so this never runs on the main actor, whoever
    /// calls it. With `askingIfNeeded` true the call does not return until the person answers
    /// the prompt. On the main actor that would stop the app answering the daemon's poll, and
    /// the daemon restarts an app that is silent for 15 seconds (`AppSupervisor`): the app
    /// would be killed while the prompt is up. The wait holds one thread of the shared pool
    /// for as long as the prompt is up, so there is one question for each browser at a time
    /// (`BrowserConsents`).
    ///
    /// Gotcha: macOS answers -600 (`AutomationConsent.notRunning`) when the browser is not
    /// running, whatever the person said before. Only a running browser can be asked about.
    @concurrent
    nonisolated static func consent(of bundleIdentifier: String, askingIfNeeded: Bool) async -> AutomationConsent {
        // Built here, off the main actor: the descriptor is not `Sendable`, so it cannot be
        // handed in from the caller.
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
        // Gotcha: `aeDesc` points into storage the descriptor owns. Without the extended
        // lifetime, an optimized build may free the descriptor right after reading the pointer,
        // before the call below uses it.
        let status: OSStatus? = withExtendedLifetime(target) {
            guard let address = target.aeDesc else { return nil }
            // Any event class and id: the consent covers every event Bastion sends the browser.
            return AEDeterminePermissionToAutomateTarget(
                address, AEEventClass(typeWildCard), AEEventID(typeWildCard), askingIfNeeded
            )
        }
        // No address is not expected for a descriptor made from a bundle identifier; it is
        // answered as a bad parameter, which is not consent.
        return AutomationConsent(status: Int(status ?? OSStatus(paramErr)))
    }

    /// Asks macOS, which shows its prompt if the person was never asked. With `opensBrowser`,
    /// for Allow in onboarding, a browser that is not running is first opened hidden and in
    /// the background, and waited for until it has finished launching (giving up after
    /// `launchPatience`, and then answering what consent says at that moment). Without it, a
    /// browser that is not running, or quits meanwhile, answers "not running".
    ///
    /// Gotcha: this is the one place Bastion starts a browser, and only for Allow, where the
    /// person asked for it; macOS can only show its prompt about a running browser. The
    /// watcher must never start one (`ScriptableBrowser`): the person may have quit it between
    /// the look and the question. The browser Allow opened is left running afterwards,
    /// hidden: quitting it again is the person's call.
    static func ask(_ browser: ScriptableBrowser, opensBrowser: Bool) async -> AutomationConsent {
        if browser.runningCopies == 0 {
            guard opensBrowser, await open(browser) else {
                return await consent(of: browser.bundleIdentifier, askingIfNeeded: false)
            }
        }
        let deadline = ContinuousClock.now + launchPatience
        var answer = await consent(of: browser.bundleIdentifier, askingIfNeeded: true)
        // Gotcha: a browser can count as finished launching a moment before it takes Apple
        // Events, and macOS then answers "not running". Allow asks again until the deadline;
        // the watcher looks again every second anyway.
        while opensBrowser, answer == .notRunning, ContinuousClock.now < deadline {
            guard await pause() else {
                break
            }
            answer = await consent(of: browser.bundleIdentifier, askingIfNeeded: true)
        }
        AppLog.watcher.notice(
            "Asked macOS whether Bastion may control \(browser.name, privacy: .public): \(String(describing: answer), privacy: .public)."
        )
        return answer
    }

    /// Opens a browser that is not running, hidden and without bringing it to the front, and
    /// waits for it to finish launching. `false` when it could not be opened, or did not
    /// finish launching within `launchPatience`.
    private static func open(_ browser: ScriptableBrowser) async -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleIdentifier) else {
            AppLog.watcher.error(
                "\(browser.name, privacy: .public) could not be found, so it was not opened to ask about it."
            )
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } catch {
            AppLog.watcher.error(
                "\(browser.name, privacy: .public) could not be opened to ask about it: \(error.localizedDescription, privacy: .private)"
            )
            return false
        }
        return await waitUntilRunning(browser)
    }

    /// Waits until the browser has finished launching (`ScriptableBrowser.runningCopies`), for
    /// `launchPatience` at most.
    ///
    /// Gotcha: `openApplication` can return before the browser has finished launching, and
    /// one that is still on its way in does not answer Apple Events.
    private static func waitUntilRunning(_ browser: ScriptableBrowser) async -> Bool {
        let deadline = ContinuousClock.now + launchPatience
        while browser.runningCopies == 0 {
            guard ContinuousClock.now < deadline, await pause() else {
                AppLog.watcher.error(
                    "\(browser.name, privacy: .public) did not finish launching in time to be asked about."
                )
                return false
            }
        }
        return true
    }

    /// Waits `launchCheckInterval`. `false` when the task was cancelled.
    private static func pause() async -> Bool {
        do {
            try await Task.sleep(for: launchCheckInterval)
            return true
        } catch {
            return false
        }
    }
}
