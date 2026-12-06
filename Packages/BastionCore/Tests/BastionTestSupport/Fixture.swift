import BastionCore
import Foundation

/// Shared test fixtures. They throw instead of crashing, so a typo in a test's sample data
/// shows up as that test failing with a clear message.
public enum Fixture {
    public struct InvalidDomain: Error, CustomStringConvertible {
        public let name: String
        public var description: String { "'\(name)' is not a valid domain name" }
    }

    public static func domain(_ name: String) throws -> Domain {
        guard let domain = Domain(host: name) else {
            throw InvalidDomain(name: name)
        }
        return domain
    }

    public static func rule(_ name: String, _ scope: DomainRule.Scope = .includingSubdomains) throws -> DomainRule {
        DomainRule(domain: try domain(name), scope: scope)
    }

    public struct InvalidDate: Error, CustomStringConvertible {
        public let text: String
        public var description: String { "'\(text)' is not an ISO 8601 date" }
    }

    /// A moment written as ISO 8601 text: `2026-11-20T10:30:00Z`.
    public static func date(_ iso: String) throws -> Date {
        guard let date = ISO8601DateFormatter().date(from: iso) else {
            throw InvalidDate(text: iso)
        }
        return date
    }

    /// A daily limit on one site and its subdomains.
    public static func limit(_ name: String, site: String, minutes: Int) throws -> LimitDefinition {
        LimitDefinition(name: name, subject: .site(rule: try rule(site)), minutesPerDay: minutes)
    }

    /// The sample limit most tests use: `YouTube`, on youtube.com and its subdomains.
    public static func youtubeLimit(minutes: Int = 30, name: String = "YouTube") throws -> LimitDefinition {
        try limit(name, site: "youtube.com", minutes: minutes)
    }

    /// An opens limit on one site and its subdomains: `count` opens a day of `minutesEach`,
    /// with `gapMinutes` after each. Its minutes a day (30) are kept but never counted.
    public static func opensLimit(
        _ name: String, site: String, count: Int = 5, minutesEach: Int = 20, gapMinutes: Int = 30
    ) throws -> LimitDefinition {
        LimitDefinition(
            name: name, subject: .site(rule: try rule(site)), minutesPerDay: 30,
            allowance: .opens(count: count, minutesEach: minutesEach, gapMinutes: gapMinutes)
        )
    }

    /// A daily limit shared by the sites of a list.
    public static func limit(_ name: String, list: UUID, minutes: Int) -> LimitDefinition {
        LimitDefinition(name: name, subject: .list(listID: list), minutesPerDay: minutes)
    }

    /// A daily limit shared by the sites of some lists plus sites of its own (and their
    /// subdomains).
    public static func limit(
        _ name: String, lists: Set<UUID>, sites: [String], minutes: Int
    ) throws -> LimitDefinition {
        LimitDefinition(
            name: name, subject: .listsAndSites(listIDs: lists, rules: try sites.map { try rule($0) }),
            minutesPerDay: minutes
        )
    }

    /// A schedule in whole hours.
    public static func schedule(
        _ name: String,
        lists: Set<UUID>,
        rules: [DomainRule] = [],
        on weekdays: Set<Weekday>,
        from start: Int,
        to end: Int
    ) -> ScheduleDefinition {
        ScheduleDefinition(
            name: name, listIDs: lists, rules: rules, weekdays: weekdays, startMinute: start * 60, endMinute: end * 60
        )
    }

    /// The value as Bastion's JSON text.
    public static func json(_ value: some Encodable) throws -> String {
        String(decoding: try BastionJSON.makeEncoder().encode(value), as: UTF8.self)
    }

    /// The value after being written as Bastion's JSON and read back.
    public static func roundTripped<Value: Codable>(_ value: Value) throws -> Value {
        try BastionJSON.makeDecoder().decode(Value.self, from: try BastionJSON.makeEncoder().encode(value))
    }
}
