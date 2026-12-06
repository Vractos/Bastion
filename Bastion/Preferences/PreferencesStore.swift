import BastionCore
import Foundation
import OSLog

/// Where the app keeps the person's own choices between launches: the accent, the shield
/// message, the notification switches and whether to check for updates. They live in the
/// app's own defaults, never in the daemon's state file, because none of them changes what
/// is blocked (see "Preferences" in docs/ARCHITECTURE.md).
/// Someone who edits them with `defaults write` gets another colour, another sentence or
/// fewer banners, and nothing more.
///
/// A value that is missing falls back to its default. One that is there but not understood
/// (written by a newer version, or by hand) also falls back, and is logged.
///
/// Gotcha: Debug and Release builds share the bundle ID, so they share these values too.
/// That is harmless here.
struct PreferencesStore {
    /// Gotcha: saved keys, never rename them.
    private enum Key {
        static let accent = "accentPreset"
        static let shieldMessageChoice = "shieldMessageChoice"
        static let ownShieldMessage = "ownShieldMessage"
        static let checksForUpdatesAutomatically = "checkForUpdatesAutomatically"

        static func notification(_ kind: NotificationKind) -> String {
            "notification.\(kind.rawValue)"
        }
    }

    let defaults: UserDefaults

    func loadAccent() -> AccentPreset {
        guard let saved = defaults.string(forKey: Key.accent) else {
            return .standard
        }
        guard let accent = AccentPreset(rawValue: saved) else {
            AppLog.preferences.error("Unknown accent preset in the preferences; using the default")
            return .standard
        }
        return accent
    }

    func save(accent: AccentPreset) {
        defaults.set(accent.rawValue, forKey: Key.accent)
    }

    func loadShieldMessageChoice() -> ShieldMessageChoice {
        guard let saved = defaults.string(forKey: Key.shieldMessageChoice) else {
            return .standard
        }
        guard let choice = ShieldMessageChoice(savedValue: saved) else {
            AppLog.preferences.error("Unknown shield message choice in the preferences; using the default")
            return .standard
        }
        return choice
    }

    func save(shieldMessageChoice: ShieldMessageChoice) {
        defaults.set(shieldMessageChoice.savedValue, forKey: Key.shieldMessageChoice)
    }

    /// The person's own words as they typed them, cut to the field's caps in case the value
    /// was written by hand.
    func loadOwnShieldMessage() -> String {
        ShieldMessage.limited(defaults.string(forKey: Key.ownShieldMessage) ?? "")
    }

    func save(ownShieldMessage: String) {
        defaults.set(ownShieldMessage, forKey: Key.ownShieldMessage)
    }

    /// The kinds whose switch is on: the saved value where there is one, the kind's default
    /// where there is none.
    func loadEnabledNotifications() -> Set<NotificationKind> {
        Set(NotificationKind.allCases.filter { kind in
            guard let saved = defaults.object(forKey: Key.notification(kind)) else {
                return kind.isOnByDefault
            }
            guard let isOn = saved as? Bool else {
                AppLog.preferences.error("A notification switch in the preferences is not on or off; using its default")
                return kind.isOnByDefault
            }
            return isOn
        })
    }

    func save(isOn: Bool, for kind: NotificationKind) {
        defaults.set(isOn, forKey: Key.notification(kind))
    }

    /// On unless the person switched it off.
    func loadChecksForUpdatesAutomatically() -> Bool {
        guard let saved = defaults.object(forKey: Key.checksForUpdatesAutomatically) else {
            return true
        }
        guard let isOn = saved as? Bool else {
            AppLog.preferences.error("The update check switch in the preferences is not on or off; using its default")
            return true
        }
        return isOn
    }

    func save(checksForUpdatesAutomatically isOn: Bool) {
        defaults.set(isOn, forKey: Key.checksForUpdatesAutomatically)
    }
}
