import Foundation

/// What Bastion tells local integrations such as the Raycast extension: the running session,
/// the presets and today's limits. App only. The app writes it to a file only the person can
/// read (`IntegrationFiles` in the app) when the integration is switched on.
///
/// It holds the names the person gave presets and limits, never the sites they block, and
/// nothing about emergency passes.
///
/// Must match Integrations/Raycast/src/status.ts, which reads it. `version` goes up when a
/// field changes meaning; new fields are only added.
public struct IntegrationStatus: Codable, Sendable, Equatable {
    public struct Session: Codable, Sendable, Equatable {
        /// The preset that started it, if one did.
        public let presetName: String?
        public let isLocked: Bool
        /// Rounded to the second, so the file is not rewritten every second.
        public let endTime: Date
        public let isEndingEarly: Bool
    }

    public struct Preset: Codable, Sendable, Equatable {
        public let id: UUID
        public let name: String
        public let minutes: Int
        public let isLocked: Bool
    }

    public struct Limit: Codable, Sendable, Equatable {
        public enum Unit: String, Codable, Sendable {
            case minutes
            case opens
        }

        public let name: String
        public let unit: Unit
        public let used: Int
        public let allowed: Int
        public let isUsedUp: Bool
    }

    public static let currentVersion = 1

    public let version: Int
    /// The scheme of the app's links (`bastion`, or `bastion-dev` for a Debug build).
    public let linkScheme: String
    public let session: Session?
    public let presets: [Preset]
    public let limits: [Limit]

    /// - Parameter runningPreset: the preset that started `session`, if one did.
    public init(
        linkScheme: String, session: SessionStatus?, runningPreset: SessionPreset?, presets: [SessionPreset],
        limits: [LimitStatus]
    ) {
        version = IntegrationStatus.currentVersion
        self.linkScheme = linkScheme
        self.session = session.map { session in
            Session(
                presetName: runningPreset?.name,
                isLocked: session.strictness == .locked,
                endTime: Date(timeIntervalSince1970: session.endTime.timeIntervalSince1970.rounded()),
                isEndingEarly: session.isEndingEarly
            )
        }
        self.presets = presets.map {
            Preset(id: $0.id, name: $0.name, minutes: Int($0.duration / 60), isLocked: $0.strictness == .locked)
        }
        self.limits = limits.map { status in
            switch status.limit.definition.allowance {
            case .timePerDay:
                Limit(
                    name: status.limit.definition.name, unit: .minutes, used: status.usedMinutes,
                    allowed: status.limit.definition.minutesPerDay,
                    isUsedUp: status.isUsedUp && !status.isLiftedByPass
                )
            case .opens(let count, _, _):
                Limit(
                    name: status.limit.definition.name, unit: .opens, used: status.opensUsed, allowed: count,
                    isUsedUp: status.opensLeft == 0 && !status.isLiftedByPass
                )
            }
        }
    }

    /// The file's bytes: sorted keys, ISO 8601 times, so a script can read it.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }
}
