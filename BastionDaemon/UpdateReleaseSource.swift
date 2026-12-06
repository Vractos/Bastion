import Foundation

/// Where the updater gets the latest release and its archive: GitHub for a real update
/// (`GitHubReleaseSource`), a local archive for a rehearsal (`LocalReleaseSource`, Debug
/// builds only). Everything else an update does is the same for both (`SystemUpdateEffects`).
protocol UpdateReleaseSource: Sendable {
    /// As `UpdateEffects.fetchLatestRelease`.
    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data)

    /// As `UpdateEffects.download`.
    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int
}
