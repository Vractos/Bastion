import BastionCore
import Observation

/// The person's own choices from Settings: the accent, the sentence at the foot of the
/// shield page, which notifications they want, and whether the app looks for a new version
/// by itself. All of them apply at once and need no cooldown, because none changes what is
/// blocked; the daemon never sees them.
///
/// Every change goes through a setter that also saves it.
/// Gotcha: no `didSet` for the saving. A `didSet` on an `@Observable` property also runs
/// for the assignments in `init`, which would write every value back while loading it.
@Observable
final class AppPreferences {
    private(set) var accent: AccentPreset
    private(set) var shieldMessageChoice: ShieldMessageChoice
    /// What the person typed in the "Your own" field, kept while another option is chosen.
    private(set) var ownShieldMessage: String
    private(set) var enabledNotifications: Set<NotificationKind>
    /// Whether `UpdateChecker` asks GitHub about once a day. Check Now works either way.
    private(set) var checksForUpdatesAutomatically: Bool

    /// `nil` in the fixed preferences of the preview renderer, which save nothing.
    @ObservationIgnored private let store: PreferencesStore?

    init(store: PreferencesStore) {
        self.store = store
        accent = store.loadAccent()
        shieldMessageChoice = store.loadShieldMessageChoice()
        ownShieldMessage = store.loadOwnShieldMessage()
        enabledNotifications = store.loadEnabledNotifications()
        checksForUpdatesAutomatically = store.loadChecksForUpdatesAutomatically()
    }

    #if DEBUG
        /// Fixed choices for the preview renderer (`Bastion/Previews`): read from nowhere and
        /// saved nowhere.
        init(
            previewAccent: AccentPreset,
            shieldMessageChoice: ShieldMessageChoice = .standard,
            ownShieldMessage: String = "",
            enabledNotifications: Set<NotificationKind> = Set(NotificationKind.allCases.filter(\.isOnByDefault)),
            checksForUpdatesAutomatically: Bool = true
        ) {
            store = nil
            accent = previewAccent
            self.shieldMessageChoice = shieldMessageChoice
            self.ownShieldMessage = ownShieldMessage
            self.enabledNotifications = enabledNotifications
            self.checksForUpdatesAutomatically = checksForUpdatesAutomatically
        }
    #endif

    /// How the shield page looks with these choices. The tab watcher reads it each time it
    /// sends a tab to the shield, so a shield already open keeps the look it was opened with.
    var shieldAppearance: ShieldAppearance {
        ShieldAppearance(accent: accent, message: shieldMessage)
    }

    /// The sentence the shield shows, cleaned up for the page; `nil` for None, and for own
    /// words left empty.
    var shieldMessage: ShieldMessage? {
        switch shieldMessageChoice {
        case .none: nil
        case .preset(let preset): ShieldMessage(preset.text)
        case .own: ShieldMessage(ownShieldMessage)
        }
    }

    func isEnabled(_ kind: NotificationKind) -> Bool {
        enabledNotifications.contains(kind)
    }

    func setAccent(_ newAccent: AccentPreset) {
        accent = newAccent
        store?.save(accent: newAccent)
    }

    func setShieldMessageChoice(_ choice: ShieldMessageChoice) {
        shieldMessageChoice = choice
        store?.save(shieldMessageChoice: choice)
    }

    /// Keeps the text as typed, cut to the field's caps (`ShieldMessage.limited`). The
    /// cleaning up for the page happens in `shieldMessage`, so a space typed at the end of
    /// a word is not taken away while the person is still typing.
    func setOwnShieldMessage(_ text: String) {
        let limited = ShieldMessage.limited(text)
        ownShieldMessage = limited
        store?.save(ownShieldMessage: limited)
    }

    /// Only the switch. Whether banners can be shown at all is the system's decision
    /// (`NotificationAuthorization`), which Settings asks for when a switch is turned on.
    func setNotification(_ kind: NotificationKind, isOn: Bool) {
        if isOn {
            enabledNotifications.insert(kind)
        } else {
            enabledNotifications.remove(kind)
        }
        store?.save(isOn: isOn, for: kind)
    }

    func setChecksForUpdatesAutomatically(_ isOn: Bool) {
        checksForUpdatesAutomatically = isOn
        store?.save(checksForUpdatesAutomatically: isOn)
    }
}
