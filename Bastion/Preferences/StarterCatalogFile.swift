import BastionCore
import Foundation
import OSLog

/// Reads the starter catalog shipped in the app bundle (`Resources/starter-lists.json`). The
/// package tests read the same file, so a mistake in it is caught before it ships; if it
/// still cannot be read here, New list offers only Empty and no list gets suggestions.
enum StarterCatalogFile {
    /// Gotcha: the file is in the synced `Bastion/Resources` folder, so Xcode copies it to
    /// `Contents/Resources` with no project edit. Must match the file name there.
    private static let name = "starter-lists"

    static func load(from bundle: Bundle = .main) -> StarterCatalog {
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            AppLog.preferences.error("The starter catalog is missing from the app bundle")
            return StarterCatalog(starters: [])
        }
        do {
            return try StarterCatalog(data: Data(contentsOf: url))
        } catch {
            AppLog.preferences.error(
                "The starter catalog could not be read: \(String(describing: error), privacy: .public)"
            )
            return StarterCatalog(starters: [])
        }
    }
}
