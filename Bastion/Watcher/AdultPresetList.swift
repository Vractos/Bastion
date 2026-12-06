import BastionCore
import Foundation
import OSLog

/// The Adult content preset as the app carries it: `adult-content.txt` in the bundle, the
/// same list the daemon writes to the hosts file. The tab watcher needs its own copy for
/// what the hosts file cannot cover: subdomains, and Safari.
///
/// Gotcha: `nonisolated`, so the list can be read off the main thread.
nonisolated enum AdultPresetList {
    /// `nil` when the list is not in the bundle or cannot be read.
    ///
    /// Gotcha: the list is not committed. `scripts/update-adult-preset.sh` fetches it before
    /// a build, so a build made without running the script has no file to bundle.
    static func matcher() -> DomainMatcher? {
        guard let file = Bundle.main.url(forResource: "adult-content", withExtension: "txt") else {
            AppLog.watcher.error(
                "The Adult content preset is unavailable: its list was not fetched before building (run scripts/update-adult-preset.sh)."
            )
            return nil
        }
        guard let data = try? Data(contentsOf: file) else {
            return nil
        }
        let domains = PresetList.domains(in: data)
        return domains.isEmpty ? nil : DomainMatcher(blockingWithSubdomains: domains)
    }
}
