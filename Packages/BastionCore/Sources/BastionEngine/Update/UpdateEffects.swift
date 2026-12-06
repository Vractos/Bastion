import Foundation

/// Everything an update does to the world, so `UpdateInstaller` decides the order and the
/// checks and is tested with a fake. The daemon supplies the real one: URLSession, `ditto`
/// through its `ToolRunner`, the Security framework and the file system.
///
/// A thrown error stops the update; its text goes to the daemon's log only (`ProblemText`),
/// so it must never quote anything from the user's lists. None of these touch them.
public protocol UpdateEffects: Sendable {
    /// An unauthenticated GET of `UpdateSource.latestReleaseURL`, with
    /// `UpdateSource.userAgent`: the HTTP status and at most
    /// `UpdateSource.maximumReleaseInfoBytes` of the body. Throws when no answer came.
    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data)

    /// Makes `directory` an empty folder that only root can open (0700, owned by root),
    /// removing whatever an earlier attempt left there.
    func prepareStaging(_ directory: URL) async throws

    /// Downloads `url` into `file` and returns how many bytes it wrote. Stops and throws once
    /// more than `maximumBytes` arrive.
    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int

    /// Unpacks the zip `archive` into `directory` (`ditto -x -k`).
    func extract(_ archive: URL, into directory: URL) async throws

    /// Whether a real file or folder is at `url`, inside the staging folder, with no symbolic
    /// link anywhere on the way there from the staging folder (`UpdateFiles.isPlainItem`).
    func itemExists(at url: URL) async -> Bool

    /// Checks the static code at `code` against `requirement`, strictly, with nested code and
    /// every architecture, and looks for the `get-task-allow` entitlement.
    func checkSignature(of code: URL, requirement: String) async -> CodeSignatureCheck

    /// `CFBundleShortVersionString` of the app bundle at `app`, as its signature covers it.
    func bundleVersion(ofApp app: URL) async -> String?

    /// `CFBundleShortVersionString` of the property list embedded in the tool at `tool`, as its
    /// signature covers it.
    func embeddedVersion(ofTool tool: URL) async -> String?

    /// Moves the installed app to `previous` and `newApp` into its place, owned by root as
    /// `scripts/install.sh` leaves it. Puts the installed app back itself if the second move
    /// fails.
    func replaceApp(at installed: URL, with newApp: URL, keepingPreviousAt previous: URL) async throws

    /// Puts the app kept by `replaceApp` back in its place, after the daemon could not be replaced.
    func restorePreviousApp(from previous: URL, to installed: URL) async throws

    /// Copies the Adult content list to the state directory (root:wheel 0600), replacing the
    /// one there atomically.
    func installPresetList(from source: URL, to destination: URL) async throws

    /// Copies `newDaemon` to `incoming`, next to the installed daemon, sets root:wheel 0755,
    /// and renames it over `installed`.
    func replaceDaemon(at installed: URL, with newDaemon: URL, copyingThrough incoming: URL) async throws
}
