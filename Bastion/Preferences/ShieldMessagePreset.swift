/// The ready-made sentences for the foot of the shield page.
/// The app owns the wording; `ShieldMessage` in the package only makes sure a text fits.
///
/// Gotcha: the raw values are what the app saves the choice under, so they must not be
/// renamed. The sentences can change freely.
enum ShieldMessagePreset: String, CaseIterable {
    case notNow
    case stillHereLater
    case backToWhatYouWereDoing

    var text: String {
        switch self {
        case .notNow: "Not now. You chose this earlier."
        case .stillHereLater: "It will still be here later."
        case .backToWhatYouWereDoing: "Back to what you were doing."
        }
    }
}
