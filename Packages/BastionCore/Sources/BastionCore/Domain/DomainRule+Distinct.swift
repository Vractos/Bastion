extension DomainRule {
    /// The rules in the order given, each once (equality includes the scope). The one way a
    /// session, a schedule or a daily limit keeps its sites of its own, so a site given twice
    /// never makes two definitions compare different.
    public static func distinct(_ rules: [DomainRule]) -> [DomainRule] {
        var seen: Set<DomainRule> = []
        return rules.filter { seen.insert($0).inserted }
    }
}
