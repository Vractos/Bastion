import BastionCore
import SwiftUI

extension EnvironmentValues {
    /// The starter catalog, read once when the app starts (`StarterCatalogFile`). Empty until
    /// `BastionApp` hands it over.
    @Entry var starterCatalog = StarterCatalog(starters: [])
}
