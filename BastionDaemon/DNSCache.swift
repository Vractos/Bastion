import Foundation
import OSLog

/// Makes the resolver forget cached answers after the hosts file changed.
enum DNSCache {
    private static let commands: [(tool: String, arguments: [String])] = [
        ("/usr/bin/dscacheutil", ["-flushcache"]),
        ("/usr/bin/killall", ["-HUP", "mDNSResponder"]),
    ]

    /// Gotcha: even after this, lookups can keep the old answer for a few seconds, and the
    /// first lookup after a large change is slow (measured: 3.8 s for 154,000 lines). That
    /// is mDNSResponder reloading after `killall` has returned; the two tools themselves
    /// take milliseconds.
    static func flush(logger: Logger) async {
        for command in commands {
            await ToolRunner.run(URL(filePath: command.tool), arguments: command.arguments, logger: logger)
        }
    }
}
