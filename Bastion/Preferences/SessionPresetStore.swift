import BastionCore
import Foundation

/// Where the app keeps the session presets (`SessionPresetBook`) and which preset started the
/// running session (`PresetSessionMark`) between launches. In the app's own defaults, never
/// in the daemon's state: a preset only describes a request.
///
/// Gotcha: the presets name the person's own sites, in defaults anything running as the
/// person can read. Accepted, as for the last session's sites (`LastSessionListStore`).
///
/// Gotcha: Debug and Release builds share the defaults domain but talk to different daemons,
/// whose lists have different IDs. Each build keeps its own presets, or one would forget the
/// other's lists.
nonisolated struct SessionPresetStore {
    #if DEBUG
        private static let bookKey = "sessionPresets.development"
        private static let markKey = "presetSessionMark.development"
    #else
        private static let bookKey = "sessionPresets"
        private static let markKey = "presetSessionMark"
    #endif

    let defaults: UserDefaults

    /// No presets when none were saved, and when what was saved cannot be read (logged).
    func loadBook() -> SessionPresetBook {
        DefaultsJSON.load(SessionPresetBook.self, forKey: SessionPresetStore.bookKey, in: defaults, what: "presets")
            ?? SessionPresetBook()
    }

    func save(_ book: SessionPresetBook) {
        DefaultsJSON.save(book, forKey: SessionPresetStore.bookKey, in: defaults, what: "presets")
    }

    func loadMark() -> PresetSessionMark? {
        DefaultsJSON.load(PresetSessionMark.self, forKey: SessionPresetStore.markKey, in: defaults, what: "preset session")
    }

    func save(_ mark: PresetSessionMark) {
        DefaultsJSON.save(mark, forKey: SessionPresetStore.markKey, in: defaults, what: "preset session")
    }
}
