/// One step of installing an update, in the order `UpdateInstaller` runs them. The daemon logs
/// each one as it starts (by its raw value, which names no file and no site).
///
/// Every step before `installPresetList` works only inside the staging folder; a failure there leaves
/// the installed copy untouched.
public enum UpdateStep: String, Sendable, CaseIterable {
    case fetchRelease
    case prepareStaging
    case download
    case extract
    case verifyApp
    case verifyDaemon
    /// Before `replaceApp`, which moves the app that was checked out of the staging folder.
    case installPresetList
    case replaceApp
    /// Always last: once the new daemon is in place, the next start runs it.
    case replaceDaemon

    /// Whether the installed app has been moved by the time the step fails, so it has to be put
    /// back (`replaceApp` does that itself).
    public var movesInstalledApp: Bool {
        switch self {
        case .fetchRelease, .prepareStaging, .download, .extract, .verifyApp, .verifyDaemon, .installPresetList:
            false
        case .replaceApp, .replaceDaemon:
            true
        }
    }
}
