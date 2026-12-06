import Foundation

/// A named set of blocked sites, such as "Social" or "Video".
public struct BlockList: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public var name: String
    public var rules: [DomainRule]

    public init(id: UUID, name: String, rules: [DomainRule] = []) {
        self.id = id
        self.name = name
        self.rules = rules
    }
}
