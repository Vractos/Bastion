import Foundation

/// Something the user wants to change about what is blocked or how strict Bastion is.
///
/// The app only says *what* it wants. Whether that blocks more (applied at once) or blocks
/// less (queued behind the cooldown) is decided by the daemon alone, so a client can never
/// pick the lenient path by choosing a different request.
///
/// Every associated value is labelled: the labels are the keys in the saved state file.
///
/// Gotcha: a case is never extended with a new field. Synthesized `Codable` does not fill in
/// a default for a missing key, so an older app's request would no longer decode. A new
/// payload is a new case, and the old one stays for the older app.
public enum Change: Sendable, Codable, Equatable {
    /// An empty list. This app sends `addListWithRules`; the case stays for an older app.
    case addList(name: String)
    /// A list with its first sites, in one request, so either all of it happens or nothing
    /// does. A rule given twice is added once.
    case addListWithRules(name: String, rules: [DomainRule])
    case renameList(listID: UUID, name: String)
    case deleteList(listID: UUID)
    case addRule(rule: DomainRule, to: RuleLocation)
    /// Several sites in one request, such as every domain of a suggested site. A rule the
    /// list already has, or one given twice, is skipped.
    case addRules(rules: [DomainRule], to: RuleLocation)
    case removeRule(rule: DomainRule, from: RuleLocation)
    case setAdultPreset(enabled: Bool)
    case setEndEarlyWait(seconds: TimeInterval)
    case setLooseningCooldown(seconds: TimeInterval)
    case addSchedule(definition: ScheduleDefinition)
    /// Replaces the whole definition. Blocks more only if the new one covers the old one.
    case updateSchedule(scheduleID: UUID, definition: ScheduleDefinition)
    case deleteSchedule(scheduleID: UUID)
    case addLimit(definition: LimitDefinition)
    /// Replaces the whole definition. Blocks less if it has more minutes or another subject.
    case updateLimit(limitID: UUID, definition: LimitDefinition)
    case deleteLimit(limitID: UUID)
    /// How many emergency passes a week (`PolicyLimits.emergencyPassesPerWeek`). Fewer applies
    /// at once; more waits the cooldown, like every loosening.
    case setEmergencyPasses(perWeek: Int)
}
