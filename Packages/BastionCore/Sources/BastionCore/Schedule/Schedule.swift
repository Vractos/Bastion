import Foundation

/// A recurring schedule the user has set up, such as "Work hours".
public struct Schedule: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public var definition: ScheduleDefinition

    public init(id: UUID, definition: ScheduleDefinition) {
        self.id = id
        self.definition = definition
    }
}
