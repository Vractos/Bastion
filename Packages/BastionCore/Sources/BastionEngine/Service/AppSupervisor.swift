import Foundation

/// Decides when the app has been silent for so long that it has to be restarted.
///
/// The app is the tab watcher: with it gone (quit, killed, or stopped with `kill -STOP`), only
/// the hosts file still blocks. It asks the daemon for the status about once a second, and
/// every request counts as a sign of life. Times are seconds on the trusted clock.
struct AppSupervisor: Sendable {
    /// Gotcha: well above the app's one-second rhythm. A Mac waking from sleep, a slow
    /// browser or a busy disk can hold one poll up for several seconds, and restarting a
    /// healthy app would close its window.
    static let silenceBeforeRestart: TimeInterval = 15
    /// A restart that did not bring the app back is repeated only this much later. Without
    /// it an app that cannot start would be restarted every tick. Once the app is heard
    /// again the pause is over: if it goes silent anew, the usual allowance applies.
    static let pauseBetweenRestarts: TimeInterval = 60

    /// A gap between two ticks longer than this means the daemon itself was not running:
    /// the Mac was asleep.
    static let longestOrdinaryTick: TimeInterval = 5

    private var lastHeard: TimeInterval
    private var lastTick: TimeInterval
    private var lastRestart: TimeInterval?

    /// Counts the daemon's own start as a sign of life, so the app has the usual time to
    /// make its first request.
    init(startingAt now: TimeInterval) {
        lastHeard = now
        lastTick = now
    }

    mutating func appWasHeard(at now: TimeInterval) {
        lastHeard = now
        lastRestart = nil
    }

    /// Called on every tick of the daemon. `true` when the app should be restarted now;
    /// answering `true` counts as the restart having been asked for.
    ///
    /// Gotcha: the clock keeps counting while the Mac sleeps. Without the first step, every
    /// wake would look like hours of silence and restart an app that was merely asleep too.
    mutating func restartIsDue(at now: TimeInterval) -> Bool {
        let sinceLastTick = now - lastTick
        lastTick = now
        if sinceLastTick > AppSupervisor.longestOrdinaryTick {
            lastHeard += sinceLastTick
        }
        guard now - lastHeard >= AppSupervisor.silenceBeforeRestart else {
            return false
        }
        if let lastRestart, now - lastRestart < AppSupervisor.pauseBetweenRestarts {
            return false
        }
        lastRestart = now
        return true
    }
}
