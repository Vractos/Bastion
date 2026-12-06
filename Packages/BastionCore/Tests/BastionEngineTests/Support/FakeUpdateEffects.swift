import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation

/// Stands in for the network, `ditto`, the Security framework and the file system while
/// `UpdateInstaller` runs. It records every call by name, in order, and does what its `Script`
/// says; by default, what a proper release of the version would do.
final class FakeUpdateEffects: UpdateEffects {
    struct Script: Sendable {
        var releaseStatusCode = 200
        var releaseBody: Data
        /// Download bytes reported; `nil` for the size the release announced.
        var downloadedBytes: Int?
        /// The effects that throw.
        var failing: Set<Call> = []
        /// The names (last path component) of release files that are not there.
        var missingItems: Set<String> = []
        var appSignature = CodeSignatureCheck.valid
        var daemonSignature = CodeSignatureCheck.valid
        var appVersion: String?
        var daemonVersion: String?

        /// What a proper release of `version` does at every step.
        init(releasing version: AppVersion, archiveSize: Int = 4_200_000) throws {
            releaseBody = try ReleaseFixture.json(for: version, archiveSize: archiveSize)
            appVersion = version.description
            daemonVersion = version.description
        }
    }

    enum Call: String, Sendable {
        case fetchLatestRelease, prepareStaging, download, extract, itemExists, checkAppSignature,
             checkDaemonSignature, bundleVersion, embeddedVersion, replaceApp, restorePreviousApp,
             installPresetList, replaceDaemon
    }

    struct Failure: Error, CustomStringConvertible {
        let call: Call
        var description: String { "\(call.rawValue) failed" }
    }

    let script: Script
    let calls = Recorder<Call>()
    /// Every URL an effect was given, by call, to check where the installer put things.
    let paths = Recorder<(Call, URL)>()

    init(_ script: Script) {
        self.script = script
    }

    /// The calls that changed the installed copy.
    var installCalls: [Call] {
        calls.values.filter { [.replaceApp, .restorePreviousApp, .installPresetList, .replaceDaemon].contains($0) }
    }

    func url(passedTo call: Call) -> [URL] {
        paths.values.filter { $0.0 == call }.map(\.1)
    }

    private func record(_ call: Call, _ urls: URL...) throws(Failure) {
        calls.record(call)
        for url in urls {
            paths.record((call, url))
        }
        if script.failing.contains(call) {
            throw Failure(call: call)
        }
    }

    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
        try record(.fetchLatestRelease)
        return (script.releaseStatusCode, script.releaseBody)
    }

    func prepareStaging(_ directory: URL) async throws {
        try record(.prepareStaging, directory)
    }

    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int {
        try record(.download, url, file)
        return script.downloadedBytes ?? maximumBytes
    }

    func extract(_ archive: URL, into directory: URL) async throws {
        try record(.extract, archive, directory)
    }

    func itemExists(at url: URL) async -> Bool {
        calls.record(.itemExists)
        paths.record((.itemExists, url))
        return !script.missingItems.contains(url.lastPathComponent)
    }

    func checkSignature(of code: URL, requirement: String) async -> CodeSignatureCheck {
        let isApp = requirement == DaemonService.clientCodeSigningRequirement
        let call: Call = isApp ? .checkAppSignature : .checkDaemonSignature
        calls.record(call)
        paths.record((call, code))
        return isApp ? script.appSignature : script.daemonSignature
    }

    func bundleVersion(ofApp app: URL) async -> String? {
        calls.record(.bundleVersion)
        paths.record((.bundleVersion, app))
        return script.appVersion
    }

    func embeddedVersion(ofTool tool: URL) async -> String? {
        calls.record(.embeddedVersion)
        paths.record((.embeddedVersion, tool))
        return script.daemonVersion
    }

    func replaceApp(at installed: URL, with newApp: URL, keepingPreviousAt previous: URL) async throws {
        try record(.replaceApp, installed, newApp, previous)
    }

    func restorePreviousApp(from previous: URL, to installed: URL) async throws {
        try record(.restorePreviousApp, previous, installed)
    }

    func installPresetList(from source: URL, to destination: URL) async throws {
        try record(.installPresetList, source, destination)
    }

    func replaceDaemon(at installed: URL, with newDaemon: URL, copyingThrough incoming: URL) async throws {
        try record(.replaceDaemon, installed, newDaemon, incoming)
    }
}
