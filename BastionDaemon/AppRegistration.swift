import Foundation
import OSLog

/// Tells Finder and the Dock that the installed app changed, so they show its current icon,
/// as `refresh_app_icon` in `scripts/install.sh` does after an upgrade.
enum AppRegistration {
    private static let sudo = URL(filePath: "/usr/bin/sudo")
    /// Must match `refresh_app_icon` in `scripts/install.sh`.
    private static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
        + "LaunchServices.framework/Support/lsregister"

    /// Registers `app` again as the person at the screen, whose Launch Services database
    /// Finder and the Dock read. Only the icon depends on this, so a failure is only logged.
    ///
    /// Gotcha: root runs `sudo -u` without a password and without a terminal; it only drops to
    /// that user.
    static func refresh(_ app: URL, logger: Logger) async {
        guard let userID = AppRestarter.consoleUserID() else {
            return
        }
        let status = await ToolRunner.run(
            sudo, arguments: ["-u", "#\(userID)", lsregister, "-f", app.path], silencesOutput: true, logger: logger
        )
        if status != 0 {
            logger.error(
                "Could not refresh the app's icon; Finder and the Dock may show the old one until the next login."
            )
        }
    }
}
