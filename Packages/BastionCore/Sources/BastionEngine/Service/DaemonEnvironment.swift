import BastionCore
import Foundation

/// The files the daemon works on and which side effects it is allowed.
public struct DaemonEnvironment: Sendable, Equatable {
    public let stateDirectory: URL
    public let hostsFile: URL
    /// The Adult content preset's list of sites; see `PresetList`.
    public let adultPresetFile: URL
    public let machServiceName: String
    public let appAgent: AppAgent
    public let flushesDNSCache: Bool

    public static let developmentRootVariable = "BASTION_DEV_ROOT"
    /// Gotcha: `scripts/install.sh` and `scripts/dev-daemon.sh` copy the list under this name.
    public static let adultPresetFileName = "adult-content.txt"
    private static let installedStateDirectory = URL(filePath: "/Library/Application Support/Bastion")

    /// The real thing: root-owned state, `/etc/hosts`, XPC and DNS flushes.
    public static let installed = DaemonEnvironment(
        stateDirectory: installedStateDirectory,
        hostsFile: URL(filePath: "/etc/hosts"),
        // Inside the state directory: root-owned and unreadable to others, like the state.
        adultPresetFile: installedStateDirectory.appending(path: adultPresetFileName),
        machServiceName: DaemonService.machServiceName,
        appAgent: AppAgent(
            label: "com.vinicius.Bastion.app",
            jobFile: URL(filePath: "/Library/LaunchAgents/com.vinicius.Bastion.app.plist")
        ),
        flushesDNSCache: true
    )

    /// A run against copies, for development: `<root>/state`, `<root>/hosts` and
    /// `<root>/adult-content.txt`, its own
    /// Mach service name and no DNS flush.
    public static func development(root: URL) -> DaemonEnvironment {
        DaemonEnvironment(
            stateDirectory: root.appending(path: "state"),
            hostsFile: root.appending(path: "hosts"),
            adultPresetFile: root.appending(path: adultPresetFileName),
            machServiceName: DaemonService.developmentMachServiceName,
            appAgent: AppAgent(
                label: "com.vinicius.Bastion.app.dev",
                jobFile: root.appending(path: "com.vinicius.Bastion.app.dev.plist")
            ),
            flushesDNSCache: false
        )
    }

    /// Decides which environment this process runs in.
    ///
    /// - Root (real or effective user) always gets the installed environment. Gotcha: the
    ///   development variable is ignored for root on purpose, so the installed daemon cannot
    ///   be pointed at other files through its environment.
    /// - Anyone else gets the development environment, but only when the build allows it and
    ///   the variable names a folder. Otherwise this throws: a non-root process must never
    ///   fall through to the real paths, where it could only fail in confusing ways.
    public static func resolve(
        variables: [String: String],
        userID: uid_t,
        effectiveUserID: uid_t,
        allowsDevelopmentOverride: Bool
    ) throws(DaemonEnvironmentError) -> DaemonEnvironment {
        if userID == 0 || effectiveUserID == 0 {
            return .installed
        }
        guard allowsDevelopmentOverride, let root = variables[developmentRootVariable], !root.isEmpty else {
            throw .mustRunAsRoot
        }
        return .development(root: URL(filePath: root))
    }
}
