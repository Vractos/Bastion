import Foundation

/// A daily limit the user has set up, such as "YouTube, 30 minutes a day".
public struct DailyLimit: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public var definition: LimitDefinition

    public init(id: UUID, definition: LimitDefinition) {
        self.id = id
        self.definition = definition
    }
}
