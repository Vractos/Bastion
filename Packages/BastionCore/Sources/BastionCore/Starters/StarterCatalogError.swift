import Foundation

/// Why the starter catalog file could not be used (`StarterCatalog.init(data:)`). The file
/// ships inside the app, so any of these is a mistake in an edit of it, caught by the
/// package tests before it ships.
public enum StarterCatalogError: Error, Sendable, Equatable {
    /// Not JSON, or not in the catalog's shape. Carries the decoder's explanation.
    case unreadable(reason: String)
    case unsupportedVersion(version: Int)
    case noStarters
    /// Empty, or with spaces around it.
    case invalidStarterID(text: String)
    case repeatedStarterID(starterID: String)
    /// Empty or too long (`PolicyLimits.nameProblem(of:)`).
    case invalidName(starterID: String)
    /// Two starters with one name, letter case and spaces ignored.
    case repeatedName(starterID: String)
    case noSites(starterID: String)
    /// Not a host name as Bastion stores it: invalid, not lowercase, or with a leading
    /// `www.` (which a rule would drop, so the file would not say what is added).
    case invalidDomain(starterID: String, text: String)
    /// The same domain twice in one starter, as a main or an extra domain.
    case repeatedDomain(starterID: String, domain: String)
}
