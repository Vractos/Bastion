import AppIntents
import BastionCore
import Foundation

/// Finds presets for the Focus filter, from the app's own saved presets. Read from the store,
/// not the model: the system may ask while the model is busy, and they are the same data.
nonisolated struct SessionPresetQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [SessionPresetEntity] {
        let book = SessionPresetStore(defaults: .standard).loadBook()
        return identifiers.compactMap(book.preset(id:)).map(SessionPresetEntity.init)
    }

    func suggestedEntities() async throws -> [SessionPresetEntity] {
        SessionPresetStore(defaults: .standard).loadBook().presets.map(SessionPresetEntity.init)
    }
}
