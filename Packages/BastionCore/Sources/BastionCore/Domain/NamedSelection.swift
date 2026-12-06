import Foundation

/// The rules over a choice of lists plus sites of its own that sessions, schedules and limits
/// share, so the daemon and the app judge every such choice the same way.
public enum NamedSelection {
    /// No list and no site at all: there is nothing to block, so the daemon refuses a session,
    /// a schedule or a limit with this choice.
    public static func choosesNothing(listIDs: Set<UUID>, rules: [DomainRule]) -> Bool {
        listIDs.isEmpty && rules.isEmpty
    }

    /// Whether the lists and sites named are at least the old ones: every old list and every
    /// old site of its own. Decided by what is named, not by the sites the lists hold now:
    /// adding a site or a list is instant, removing one waits.
    ///
    /// Gotcha: rules compare with their scope, so swapping a domain-only rule for the same
    /// domain with subdomains counts as a removal and waits (conservative on purpose).
    public static func names(
        listIDs: Set<UUID>, rules: [DomainRule], atLeast oldListIDs: Set<UUID>, _ oldRules: [DomainRule]
    ) -> Bool {
        oldListIDs.isSubset(of: listIDs) && Set(oldRules).isSubset(of: Set(rules))
    }
}
