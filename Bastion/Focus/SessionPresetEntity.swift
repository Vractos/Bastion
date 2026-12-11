import AppIntents
import BastionCore
import Foundation

/// A session preset as the system's Focus settings see it: the choice in Bastion's Focus
/// filter (`BastionFocusFilter`). Only its name leaves the app, never its sites.
nonisolated struct SessionPresetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Session preset"
    static let defaultQuery = SessionPresetQuery()

    let id: UUID
    let name: String

    init(_ preset: SessionPreset) {
        id = preset.id
        name = preset.name
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}
