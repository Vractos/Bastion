import BastionCore
import Foundation

/// What the preset editor is open on: a preset that exists, or a new one that starts from a
/// session chosen on Now.
struct PresetEditing: Identifiable {
    var preset: SessionPreset
    let isNew: Bool

    var id: UUID {
        preset.id
    }
}
