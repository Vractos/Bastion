import BastionCore
import Foundation
import Observation

/// Turns a preset's macOS Focus on while its session runs, when the person switched it on in
/// Settings. The rules are `FocusSyncDecider`'s; this keeps the state, saves it, and runs the
/// helper shortcut (`FocusShortcutRunner`).
@Observable
final class FocusSync {
    /// Whether the helper shortcut was found the last time anyone looked.
    enum ShortcutStatus: Equatable {
        case unknown
        case found
        case missing
    }

    #if DEBUG
        private static let enabledKey = "focusSyncEnabled.development"
        private static let stateKey = "focusSyncState.development"
    #else
        private static let enabledKey = "focusSyncEnabled"
        private static let stateKey = "focusSyncState"
    #endif

    private(set) var isEnabled: Bool
    private(set) var shortcutStatus = ShortcutStatus.unknown
    /// The last run of the shortcut failed; cleared by the next one that works.
    private(set) var lastRunFailed = false

    @ObservationIgnored private var state: FocusSyncState
    /// `nil` for the preview renderer, which saves and runs nothing.
    @ObservationIgnored private let defaults: UserDefaults?
    /// Runs one action after the other, in the order they were decided.
    @ObservationIgnored private var queue: Task<Void, Never>?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: FocusSync.enabledKey)
        state = FocusSync.loadState(from: defaults)
    }

    #if DEBUG
        init(previewEnabled: Bool, shortcutStatus: ShortcutStatus) {
            defaults = nil
            isEnabled = previewEnabled
            self.shortcutStatus = shortcutStatus
            state = FocusSyncState()
        }
    #endif

    func setEnabled(_ isOn: Bool) {
        isEnabled = isOn
        defaults?.set(isOn, forKey: FocusSync.enabledKey)
        if !isOn {
            // What it turned on stays on: the person can turn it off. It is forgotten, so
            // switching back on never turns off a Focus the person kept.
            save(FocusSyncState())
        }
    }

    /// Looks for the helper shortcut again, for Settings.
    func checkShortcut() async {
        guard defaults != nil else {
            return
        }
        shortcutStatus = await FocusShortcutRunner.isInstalled() ? .found : .missing
    }

    /// Called with each snapshot.
    func update(runningSessionID: UUID?, mark: PresetSessionMark?, focusName: String?) {
        guard isEnabled, defaults != nil else {
            return
        }
        let decision = FocusSyncDecider.decide(
            state, runningSessionID: runningSessionID, mark: mark, focusName: focusName
        )
        guard decision.state != state else {
            return
        }
        // Saved first: a restart between saving and running never runs an action twice.
        save(decision.state)
        let previous = queue
        queue = Task {
            await previous?.value
            for action in decision.actions {
                lastRunFailed = !(await FocusShortcutRunner.perform(action))
            }
        }
    }

    /// Nothing turned on when nothing was saved, and when what was saved cannot be read
    /// (logged): a Focus turned on before then stays on until the person turns it off.
    private static func loadState(from defaults: UserDefaults) -> FocusSyncState {
        DefaultsJSON.load(FocusSyncState.self, forKey: stateKey, in: defaults, what: "Focus state") ?? FocusSyncState()
    }

    private func save(_ state: FocusSyncState) {
        self.state = state
        if let defaults {
            DefaultsJSON.save(state, forKey: FocusSync.stateKey, in: defaults, what: "Focus state")
        }
    }
}
