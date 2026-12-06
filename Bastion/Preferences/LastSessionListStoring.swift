import Foundation

/// Where `AppModel` keeps what the most recent session blocked (`LastSessionChoice`).
/// `LastSessionListStore` keeps it in the app's defaults; the preview renderer's model has one
/// that holds a fixed choice and saves nothing.
protocol LastSessionListStoring {
    func load() -> LastSessionChoice
    func save(_ choice: LastSessionChoice)
}
