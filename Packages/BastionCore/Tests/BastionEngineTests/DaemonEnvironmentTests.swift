import BastionEngine
import Foundation
import Testing

@Suite struct DaemonEnvironmentTests {
    private let developmentVariables = [DaemonEnvironment.developmentRootVariable: "/tmp/bastion-dev"]

    private func resolve(
        variables: [String: String] = [:], userID: uid_t, effectiveUserID: uid_t, allowsOverride: Bool
    ) throws(DaemonEnvironmentError) -> DaemonEnvironment {
        try DaemonEnvironment.resolve(
            variables: variables,
            userID: userID,
            effectiveUserID: effectiveUserID,
            allowsDevelopmentOverride: allowsOverride
        )
    }

    @Test func rootAlwaysGetsTheRealFiles() throws {
        #expect(try resolve(userID: 0, effectiveUserID: 0, allowsOverride: false) == .installed)
        #expect(DaemonEnvironment.installed.hostsFile.path == "/etc/hosts")
        #expect(DaemonEnvironment.installed.machServiceName == "com.vinicius.Bastion.daemon")
    }

    @Test(arguments: [(0, 0), (501, 0), (0, 501)] as [(uid_t, uid_t)])
    func rootCannotBeRedirectedThroughTheEnvironment(userID: uid_t, effectiveUserID: uid_t) throws {
        let resolved = try resolve(
            variables: developmentVariables, userID: userID, effectiveUserID: effectiveUserID, allowsOverride: true
        )
        #expect(resolved == .installed)
    }

    @Test func aDeveloperRunWorksOnCopies() throws {
        let resolved = try resolve(
            variables: developmentVariables, userID: 501, effectiveUserID: 501, allowsOverride: true
        )
        #expect(resolved.hostsFile.path == "/tmp/bastion-dev/hosts")
        #expect(resolved.stateDirectory.path == "/tmp/bastion-dev/state")
        #expect(resolved.machServiceName == "com.vinicius.Bastion.daemon.dev")
        #expect(!resolved.flushesDNSCache)
        #expect(resolved.adultPresetFile.path == "/tmp/bastion-dev/adult-content.txt")
        #expect(resolved.appAgent.label == "com.vinicius.Bastion.app.dev")
        #expect(resolved.appAgent.jobFile.path == "/tmp/bastion-dev/com.vinicius.Bastion.app.dev.plist")
    }

    @Test func anOrdinaryUserWithoutADevelopmentFolderIsRefused() {
        #expect(throws: DaemonEnvironmentError.mustRunAsRoot) {
            try resolve(userID: 501, effectiveUserID: 501, allowsOverride: true)
        }
        #expect(throws: DaemonEnvironmentError.mustRunAsRoot) {
            try resolve(
                variables: [DaemonEnvironment.developmentRootVariable: ""], userID: 501, effectiveUserID: 501,
                allowsOverride: true
            )
        }
    }

    @Test func aReleaseBuildHasNoDevelopmentMode() {
        #expect(throws: DaemonEnvironmentError.mustRunAsRoot) {
            try resolve(variables: developmentVariables, userID: 501, effectiveUserID: 501, allowsOverride: false)
        }
    }
}
