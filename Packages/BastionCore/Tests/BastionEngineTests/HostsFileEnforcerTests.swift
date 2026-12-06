import BastionTestSupport
import Foundation
import Testing

@testable import BastionEngine

@Suite struct HostsFileEnforcerTests {
    private let directory: TemporaryDirectory
    private let hostsFile: URL
    private let enforcer: HostsFileEnforcer
    private let original = "127.0.0.1\tlocalhost\n"

    init() throws {
        directory = try TemporaryDirectory()
        hostsFile = directory.file("hosts")
        enforcer = HostsFileEnforcer(fileURL: hostsFile)
        try Data(original.utf8).write(to: hostsFile)
    }

    private func section(_ names: String...) throws -> HostsSection {
        HostsSection(blocking: try names.map(Fixture.domain))
    }

    private func contents() throws -> String {
        try String(contentsOf: hostsFile, encoding: .utf8)
    }

    private func fileType() throws -> FileAttributeType? {
        try FileManager.default.attributesOfItem(atPath: hostsFile.path)[.type] as? FileAttributeType
    }

    @Test func writesTheSectionOnceAndThenLeavesTheFileAlone() throws {
        let blocked = try section("x.com")
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try contents() == blocked.applied(to: original))

        let afterFirstWrite = try #require(enforcer.fingerprint())
        #expect(try enforcer.enforce(blocked) == .alreadyApplied)
        #expect(enforcer.fingerprint() == afterFirstWrite)
    }

    @Test func doesNotTouchTheFileWhenNothingIsBlocked() throws {
        let before = enforcer.fingerprint()
        #expect(try enforcer.enforce(try section()) == .alreadyApplied)
        #expect(enforcer.fingerprint() == before)
    }

    @Test func repairsAFileSomeoneEdited() throws {
        let blocked = try section("x.com", "reddit.com")
        _ = try enforcer.enforce(blocked)
        let verified = enforcer.fingerprint()

        try Data((original + "10.0.0.5 mine\n").utf8).write(to: hostsFile)
        #expect(enforcer.fingerprint() != verified)
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try contents() == blocked.applied(to: original + "10.0.0.5 mine\n"))
    }

    @Test func theFingerprintChangesEvenWhenTheModificationTimeIsPutBack() throws {
        _ = try enforcer.enforce(try section("x.com"))
        let verified = enforcer.fingerprint()
        let attributes = try FileManager.default.attributesOfItem(atPath: hostsFile.path)

        let handle = try FileHandle(forWritingTo: hostsFile)
        try handle.write(contentsOf: Data("999".utf8))
        try handle.close()
        try FileManager.default.setAttributes(
            [.modificationDate: try #require(attributes[.modificationDate])], ofItemAtPath: hostsFile.path
        )
        #expect(enforcer.fingerprint() != verified)
    }

    @Test func recreatesAMissingFileWithTheSystemDefaults() throws {
        try FileManager.default.removeItem(at: hostsFile)
        #expect(enforcer.fingerprint() == nil)

        let blocked = try section("x.com")
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try contents() == blocked.applied(to: HostsFileEnforcer.defaultContents))
        #expect(try contents().contains("127.0.0.1\tlocalhost\n"))
    }

    @Test func leavesAMissingFileMissingWhenNothingIsBlocked() throws {
        try FileManager.default.removeItem(at: hostsFile)
        #expect(try enforcer.enforce(try section()) == .alreadyApplied)
        #expect(!FileManager.default.fileExists(atPath: hostsFile.path))
    }

    @Test func leavesTheFileWorldReadable() throws {
        _ = try enforcer.enforce(try section("x.com"))
        let permissions =
            try FileManager.default.attributesOfItem(atPath: hostsFile.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o644)
    }

    @Test func repairsAFileWithBytesThatAreNotTextAndKeepsThem() throws {
        let stray = Data([0xFF, 0xFE, 0x00, 0xC3, 0x28, 0x0A])
        try (Data(original.utf8) + stray).write(to: hostsFile)

        let blocked = try section("x.com")
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try Data(contentsOf: hostsFile) == Data(original.utf8) + stray + Data(blocked.text.utf8))
        #expect(try enforcer.enforce(blocked) == .alreadyApplied)
    }

    @Test func aSymlinkHasNoFingerprintAndIsReplacedByARealFile() throws {
        let blocked = try section("x.com")
        _ = try enforcer.enforce(blocked)
        let target = directory.file("target")
        try FileManager.default.moveItem(at: hostsFile, to: target)
        try FileManager.default.createSymbolicLink(at: hostsFile, withDestinationURL: target)

        #expect(enforcer.fingerprint() == nil)
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try fileType() == .typeRegular)
        #expect(try contents() == blocked.applied(to: original))
        #expect(enforcer.fingerprint() != nil)
    }

    @Test func clearsAnImmutableFlagBeforeRepairing() throws {
        #expect(chflags(hostsFile.path, UInt32(UF_IMMUTABLE)) == 0)
        let blocked = try section("x.com")
        #expect(try enforcer.enforce(blocked) == .rewritten)
        #expect(try contents() == blocked.applied(to: original))
    }

    @Test func failsLoudlyWhenThePathIsADirectory() throws {
        try FileManager.default.removeItem(at: hostsFile)
        try FileManager.default.createDirectory(at: hostsFile, withIntermediateDirectories: false)
        #expect(enforcer.fingerprint() == nil)
        #expect(throws: (any Error).self) { try enforcer.enforce(try section("x.com")) }
    }

    @Test func readsTheSectionAlreadyInTheFile() throws {
        _ = try enforcer.enforce(try section("x.com", "reddit.com"))
        #expect(try enforcer.existingSection().names == ["reddit.com", "x.com"])
    }
}
