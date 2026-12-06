import BastionCore
import BastionEngine
import Foundation
import Testing

/// The Security framework checks the updater makes before installing anything, against
/// system code and against copies of a system tool signed ad hoc in a scratch folder.
@Suite struct CodeSignatureVerifierTests {
    private static let systemTool = URL(filePath: "/usr/bin/true")
    private static let systemApp = URL(filePath: "/System/Applications/Calculator.app")
    /// The code requirement language's constant that any valid signature satisfies.
    private static let anyValidSignature = "always"

    private let directory: TemporaryDirectory

    init() throws {
        directory = try TemporaryDirectory()
    }

    /// A copy of a system tool signed ad hoc, with the `get-task-allow` entitlement or not.
    private func signedCopy(named name: String, debuggable: Bool) throws -> URL {
        let copy = directory.file(name)
        try FileManager.default.copyItem(at: Self.systemTool, to: copy)
        var arguments = ["--force", "--sign", "-"]
        if debuggable {
            let entitlements = directory.file("\(name).entitlements")
            let plist = try PropertyListSerialization.data(
                fromPropertyList: ["com.apple.security.get-task-allow": true], format: .xml, options: 0
            )
            try plist.write(to: entitlements)
            arguments += ["--entitlements", entitlements.path]
        }
        let codesign = Process()
        codesign.executableURL = URL(filePath: "/usr/bin/codesign")
        codesign.arguments = arguments + [copy.path]
        codesign.standardOutput = FileHandle.nullDevice
        codesign.standardError = FileHandle.nullDevice
        try codesign.run()
        codesign.waitUntilExit()
        try #require(codesign.terminationStatus == 0, "codesign failed")
        return copy
    }

    @Test func systemCodeIsValidButNotOurs() {
        #expect(CodeSignatureVerifier.check(Self.systemTool, requirement: "anchor apple") == .valid)
        #expect(CodeSignatureVerifier.check(Self.systemApp, requirement: "anchor apple") == .valid)
        for requirement in [DaemonService.clientCodeSigningRequirement, DaemonService.daemonCodeSigningRequirement] {
            #expect(CodeSignatureVerifier.check(Self.systemTool, requirement: requirement) == .notSatisfied)
            #expect(CodeSignatureVerifier.check(Self.systemApp, requirement: requirement) == .notSatisfied)
        }
    }

    @Test func anAdHocSignatureIsNotOurs() throws {
        let copy = try signedCopy(named: "tool", debuggable: false)
        #expect(CodeSignatureVerifier.check(copy, requirement: Self.anyValidSignature) == .valid)
        #expect(CodeSignatureVerifier.check(copy, requirement: DaemonService.daemonCodeSigningRequirement) == .notSatisfied)
    }

    @Test func aDebuggableBuildIsReportedAsSuch() throws {
        let copy = try signedCopy(named: "debuggable", debuggable: true)
        #expect(CodeSignatureVerifier.check(copy, requirement: Self.anyValidSignature) == .debuggable)
    }

    @Test func damagedUnsignedOrMissingCodeFails() throws {
        let damaged = try signedCopy(named: "damaged", debuggable: false)
        let handle = try FileHandle(forWritingTo: damaged)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("appended after signing".utf8))
        try handle.close()
        let unsigned = directory.file("unsigned.txt")
        try Data("not code".utf8).write(to: unsigned)
        for code in [damaged, unsigned, directory.file("missing")] {
            #expect(CodeSignatureVerifier.check(code, requirement: Self.anyValidSignature) == .notSatisfied)
        }
        // A requirement that does not compile satisfies nothing.
        #expect(CodeSignatureVerifier.check(Self.systemTool, requirement: "not a requirement") == .notSatisfied)
    }

    @Test func theVersionIsTheOneTheSignatureCovers() throws {
        let bundle = try #require(Bundle(url: Self.systemApp))
        let version = try #require(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(CodeSignatureVerifier.signedVersion(of: Self.systemApp) == version)
        // A tool without an embedded property list has no version.
        #expect(CodeSignatureVerifier.signedVersion(of: Self.systemTool) == nil)
        #expect(CodeSignatureVerifier.signedVersion(of: directory.file("missing")) == nil)
    }
}
