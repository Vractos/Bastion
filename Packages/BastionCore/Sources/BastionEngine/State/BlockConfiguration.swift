import BastionCore
import Foundation

/// What the user has set up: lists, the always-on rules, the preset switch, the schedules,
/// the daily limits and the cooldowns.
/// This is the part of the state that `Change` requests act on.
public struct BlockConfiguration: Sendable, Equatable {
    public internal(set) var lists: [BlockList] = []
    public internal(set) var alwaysOnRules: [DomainRule] = []
    public internal(set) var isAdultPresetEnabled = false
    public internal(set) var schedules: [Schedule] = []
    public internal(set) var limits: [DailyLimit] = []
    public internal(set) var cooldowns = Cooldowns()
    /// Emergency passes a week; 0 (off) unless the person raised it, which waited the cooldown.
    public internal(set) var emergencyPassesPerWeek = 0

    init() {}

    func existingList(_ listID: UUID) -> BlockList? {
        lists.first { $0.id == listID }
    }

    func list(_ listID: UUID) throws(PolicyError) -> BlockList {
        guard let list = existingList(listID) else {
            throw .unknownList(listID: listID)
        }
        return list
    }

    /// The lists with these IDs, in the user's own order. Throws if any ID is unknown.
    func lists(withIDs listIDs: Set<UUID>) throws(PolicyError) -> [BlockList] {
        for listID in listIDs {
            _ = try list(listID)
        }
        return lists.chosen(listIDs)
    }

    func rules(at location: RuleLocation) throws(PolicyError) -> [DomainRule] {
        switch location {
        case .alwaysOnList:
            alwaysOnRules
        case .list(let listID):
            try list(listID).rules
        }
    }
}

extension BlockConfiguration: Codable {
    private enum CodingKeys: String, CodingKey {
        case lists
        case alwaysOnRules
        case isAdultPresetEnabled
        case schedules
        case limits
        case cooldowns
        case emergencyPassesPerWeek
    }

    /// Gotcha: written by hand because the synthesised decoder fails on any missing key. A
    /// setting added in a later version must not make an older state file unreadable: for a
    /// blocker, "could not read the state" must never turn into "nothing is blocked".
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lists = try container.decodeIfPresent([BlockList].self, forKey: .lists) ?? []
        alwaysOnRules = try container.decodeIfPresent([DomainRule].self, forKey: .alwaysOnRules) ?? []
        isAdultPresetEnabled = try container.decodeIfPresent(Bool.self, forKey: .isAdultPresetEnabled) ?? false
        schedules = try container.decodeIfPresent([Schedule].self, forKey: .schedules) ?? []
        limits = try container.decodeIfPresent([DailyLimit].self, forKey: .limits) ?? []
        cooldowns = try container.decodeIfPresent(Cooldowns.self, forKey: .cooldowns) ?? Cooldowns()
        // A file from before passes: off, so an update never hands one out.
        emergencyPassesPerWeek = try container.decodeIfPresent(Int.self, forKey: .emergencyPassesPerWeek) ?? 0
    }
}
