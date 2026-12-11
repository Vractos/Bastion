import BastionCore
import Foundation
import Observation

/// The session presets and which one started the running session. The rules are
/// `SessionPresetBook`'s, in `BastionCore`, where they are tested; this keeps the value and
/// saves it when it changed.
@Observable
final class SessionPresetLibrary {
    private(set) var book: SessionPresetBook
    /// Which preset started the most recent session started from a preset. It may name a
    /// session that has ended: compare its `sessionID` with the snapshot's
    /// (`AppModel.runningPreset`).
    private(set) var mark: PresetSessionMark?
    /// A Locked preset chosen in the menu bar panel, which the Now screen takes up for the
    /// person to start from there (`takePresetToConfirm`).
    private(set) var presetToConfirm: UUID?

    /// `nil` for the preview renderer, which saves nothing.
    @ObservationIgnored private let store: SessionPresetStore?

    init(store: SessionPresetStore) {
        self.store = store
        book = store.loadBook()
        mark = store.loadMark()
    }

    #if DEBUG
        /// Fixed presets for the preview renderer: read from nowhere, saved nowhere.
        init(previewPresets: [SessionPreset], presetToConfirm: UUID? = nil) {
            store = nil
            book = SessionPresetBook(presets: previewPresets)
            self.presetToConfirm = presetToConfirm
        }
    #endif

    var presets: [SessionPreset] {
        book.presets
    }

    func preset(id: UUID) -> SessionPreset? {
        book.preset(id: id)
    }

    /// Saves a new preset or an edited one; returns why it could not be saved.
    @discardableResult
    func save(_ preset: SessionPreset) -> SessionPresetProblem? {
        var changed = book
        if let problem = changed.save(preset) {
            return problem
        }
        take(changed)
        return nil
    }

    func delete(id: UUID) {
        var changed = book
        changed.delete(id: id)
        take(changed)
    }

    /// Forgets the lists deleted since: called with each new set of lists from the daemon.
    func forgetLists(notIn lists: [BlockList]) {
        var changed = book
        if changed.forgetLists(notIn: lists) {
            take(changed)
        }
    }

    func record(_ mark: PresetSessionMark) {
        guard mark != self.mark else {
            return
        }
        self.mark = mark
        store?.save(mark)
    }

    func askToConfirm(_ presetID: UUID) {
        presetToConfirm = presetID
    }

    /// The preset the menu bar asked to confirm, once.
    func takePresetToConfirm() -> SessionPreset? {
        defer { presetToConfirm = nil }
        return presetToConfirm.flatMap(preset(id:))
    }

    private func take(_ changed: SessionPresetBook) {
        guard changed != book else {
            return
        }
        book = changed
        store?.save(changed)
    }
}
