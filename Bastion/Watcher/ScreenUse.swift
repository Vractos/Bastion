import AppKit
import CoreGraphics

/// What macOS says about who is in front of the screen right now. The tab watcher asks once
/// a second, to tell time spent on a site from a page that is merely open.
enum ScreenUse {
    /// Gotcha: this key is in no header. The session dictionary carries it only while the
    /// screen is locked (checked on macOS 27: `1` while locked), so a missing key means
    /// "not locked". If a later macOS drops it, a locked screen would count as in use and a
    /// limited page left in front would use up its minutes behind the lock.
    private static let screenIsLockedKey = "CGSSessionScreenIsLocked"

    /// What the login session says right now, from one copy of its dictionary.
    ///
    /// - `isSessionOnScreen`: `false` when another person has switched in and this login
    ///   session is in the background, and when there is no session at all.
    /// - `isScreenInUse`: `false` while the display is asleep or the screen is locked, and
    ///   whenever `askingTheDisplay` is `false`: the display is only asked while a limit can
    ///   be in use.
    ///
    /// Gotcha: only the main display is asked. With the lid closed and an outside display
    /// connected, that display is the main one.
    static func current(askingTheDisplay: Bool) -> (isSessionOnScreen: Bool, isScreenInUse: Bool) {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
        func value(_ key: String) -> Bool {
            session[key] as? Bool ?? false
        }
        let isScreenInUse = askingTheDisplay && CGDisplayIsAsleep(CGMainDisplayID()) == 0 && !value(screenIsLockedKey)
        return (value(kCGSessionOnConsoleKey), isScreenInUse)
    }

    /// The bundle identifier of the application in front, if it has one.
    static var frontmostBundleIdentifier: String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}
