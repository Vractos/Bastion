import BastionCore
import Foundation

/// What the most recent session blocked besides what is always on: its lists and its sites
/// of its own. The menu bar's quick start reuses it.
struct LastSessionChoice: Equatable {
    var listIDs: Set<UUID>
    /// In the order the session was given them.
    var rules: [DomainRule]
}
