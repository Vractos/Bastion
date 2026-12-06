import Foundation

/// The two waiting times that give Bastion its friction, in seconds.
public struct Cooldowns: Sendable, Equatable {
    /// How long a Normal session keeps running after an early end is requested.
    public var endEarlyWait: TimeInterval
    /// How long any change that blocks less waits before it applies.
    public var loosening: TimeInterval

    public init(
        endEarlyWait: TimeInterval = PolicyLimits.defaultEndEarlyWait,
        loosening: TimeInterval = PolicyLimits.defaultLooseningCooldown
    ) {
        self.endEarlyWait = endEarlyWait
        self.loosening = loosening
    }
}

extension Cooldowns: Codable {
    private enum CodingKeys: String, CodingKey {
        case endEarlyWait
        case loosening
    }

    /// A missing value falls back to its default, so files written by older versions load.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Cooldowns()
        self.init(
            endEarlyWait: try container.decodeIfPresent(TimeInterval.self, forKey: .endEarlyWait)
                ?? defaults.endEarlyWait,
            loosening: try container.decodeIfPresent(TimeInterval.self, forKey: .loosening) ?? defaults.loosening
        )
    }
}
