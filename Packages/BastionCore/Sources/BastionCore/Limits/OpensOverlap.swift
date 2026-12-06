import Foundation

/// How an opens limit shares sites with other opens limits. Each blocks a shared site except
/// while an open of its own runs, so an open of one alone does not unblock it. App only: it
/// words a warning; the daemon refuses an open by `OpenAvailability`.
public struct OpensOverlap: Sendable, Equatable {
    /// What it shares with one other limit.
    public struct Shared: Sendable, Equatable {
        public let otherName: String
        /// The sites both cover, each once.
        public let sites: [Domain]

        public init(otherName: String, sites: [Domain]) {
            self.otherName = otherName
            self.sites = sites
        }
    }

    /// One for each other limit that shares a site, in the order of the limits.
    public let shared: [Shared]
    /// Whether an open of the limit can ever start, with the other limits as they are.
    public let canEverOpen: Bool

    public init(shared: [Shared], canEverOpen: Bool) {
        self.shared = shared
        self.canEverOpen = canEverOpen
    }

    /// The overlap of every opens limit that has one, by the limit's identifier. The lists are
    /// taken as they are now.
    public static func all(among limits: [DailyLimit], lists: [BlockList]) -> [UUID: OpensOverlap] {
        let coverages = coverages(of: limits, lists: lists)
        var overlaps: [UUID: OpensOverlap] = [:]
        for coverage in coverages {
            overlaps[coverage.id] = overlap(of: coverage, among: coverages)
        }
        return overlaps
    }

    /// The overlap of one limit as it is being edited, which stands in for the saved limit
    /// with its identifier, if there is one; `nil` when it shares no site.
    public static func of(_ edited: DailyLimit, among limits: [DailyLimit], lists: [BlockList]) -> OpensOverlap? {
        let coverages = coverages(of: [edited] + limits.filter { $0.id != edited.id }, lists: lists)
        guard let coverage = coverages.first, coverage.id == edited.id else {
            return nil
        }
        return overlap(of: coverage, among: coverages)
    }

    /// What one limit covers.
    private struct Coverage {
        let id: UUID
        let name: String
        let sites: [Domain]
        let matcher: DomainMatcher
        /// What it blocks while no open of it runs.
        let source: ActiveBlocks.Source

        init(of limit: DailyLimit, lists: [BlockList]) {
            let rules = limit.definition.subject.rules(in: lists)
            id = limit.id
            name = limit.definition.name
            sites = rules.map(\.domain)
            matcher = DomainMatcher(rules: rules)
            source = ActiveBlocks.Source(reason: .opensLimit(limitID: limit.id), rules: rules)
        }

        /// Gotcha: both ways, as youtube.com with its subdomains covers m.youtube.com and not
        /// the other way round.
        func sitesShared(with other: Coverage) -> [Domain] {
            var seen: Set<Domain> = []
            let shared = sites.filter(other.matcher.blocks) + other.sites.filter(matcher.blocks)
            return shared.filter { seen.insert($0).inserted }
        }
    }

    private static func coverages(of limits: [DailyLimit], lists: [BlockList]) -> [Coverage] {
        limits.filter(\.definition.allowance.isOpens).map { Coverage(of: $0, lists: lists) }
    }

    private static func overlap(of mine: Coverage, among coverages: [Coverage]) -> OpensOverlap? {
        let shared = coverages.filter { $0.id != mine.id }.compactMap { other -> Shared? in
            let sites = mine.sitesShared(with: other)
            return sites.isEmpty ? nil : Shared(otherName: other.name, sites: sites)
        }
        guard !shared.isEmpty else {
            return nil
        }
        return OpensOverlap(shared: shared, canEverOpen: !stuckLimits(among: coverages).contains(mine.id))
    }

    /// The limits whose open can never start, whatever else is open. A limit can open once
    /// some site of its own is blocked by no other limit but those that can open before it;
    /// whether it is blocked is the rule the daemon refuses an open by
    /// (`ActiveBlocks.blocksEvery`).
    ///
    /// Gotcha: not judged pair by pair. Wide (x.com and reddit.com) beside X (x.com) can open,
    /// and X can open while Wide is; but with a third limit on reddit.com none of them can.
    private static func stuckLimits(among coverages: [Coverage]) -> Set<UUID> {
        var stuck = coverages
        while let index = stuck.firstIndex(where: { candidate in
            !ActiveBlocks(sources: stuck.map(\.source), includesAdultPreset: false)
                .blocksEvery(candidate.sites, besides: candidate.source.reason)
        }) {
            stuck.remove(at: index)
        }
        return Set(stuck.map(\.id))
    }
}
