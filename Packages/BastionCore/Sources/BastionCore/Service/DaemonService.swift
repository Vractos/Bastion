/// How the app and the daemon find and recognise each other.
public enum DaemonService {
    /// Mach service name the root daemon listens on and the app connects to.
    public static let machServiceName = "com.vinicius.Bastion.daemon"
    /// The service a development daemon registers in the user's own launchd domain. It runs
    /// as the user and works on scratch copies, never on the real hosts file.
    public static let developmentMachServiceName = "com.vinicius.Bastion.daemon.dev"

    public static let appBundleIdentifier = "com.vinicius.Bastion"
    public static let daemonIdentifier = "com.vinicius.Bastion.daemon"
    public static let teamIdentifier = "7D5W9LY3UA"

    /// Larger messages are refused before they are decoded. Most requests are a few hundred
    /// bytes. The largest carries a list name and `PolicyLimits.maximumRulesPerChange` rules,
    /// about 30 KiB even when every domain name is as long as a name can be.
    public static let maximumRequestBytes = 64 * 1024

    /// What a process must be to talk to the daemon: our app, signed by our team.
    public static let clientCodeSigningRequirement = requirement(identifier: appBundleIdentifier)

    /// What the app requires of whoever answers on the Mach service: our daemon, signed by our
    /// team. Gotcha: without this check, any process of the user could register the same
    /// service name in the user's own launchd domain and tell the watcher "nothing is blocked".
    public static let daemonCodeSigningRequirement = requirement(identifier: daemonIdentifier)

    /// Gotcha: this pins the team ID and the identifier, not the certificate's name. The name
    /// changes whenever the development certificate is reissued (about once a year); the team
    /// ID does not.
    private static func requirement(identifier: String) -> String {
        "identifier \"\(identifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(teamIdentifier)\""
    }
}
