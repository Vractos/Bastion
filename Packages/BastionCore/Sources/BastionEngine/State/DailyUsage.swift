import Foundation

/// How long each daily limit has been used on one local day, and how many opens each opens
/// limit has started. Created and changed only by `BlockingState`, and saved with it, so a
/// restart does not hand the day's budget back.
///
/// The count of opens resets with the minutes, in `BlockingState.startNewDay`: the rules that
/// hold a new day to 20 trusted hours and keep a date set back from clearing anything apply to
/// it as they do to minutes. An entry that holds only opens counts as usage, so its reset is a
/// `.dailyUsageReset` too.
public struct DailyUsage: Sendable, Codable, Equatable {
    /// Gotcha: a list of entries, not a dictionary keyed by the limit's ID. A dictionary
    /// with `UUID` keys is saved as an unlabelled array of alternating keys and values.
    public struct Entry: Sendable, Codable, Equatable {
        public let limitID: UUID
        public internal(set) var seconds: TimeInterval
        /// Opens started today; 0 for a limit of time a day.
        public internal(set) var opens: Int
    }

    /// The local day this usage belongs to (`ClockReading.localDay`).
    public let day: Int
    public private(set) var entries: [Entry]

    init(day: Int) {
        self.day = day
        entries = []
    }

    public func seconds(for limitID: UUID) -> TimeInterval {
        entries.first { $0.limitID == limitID }?.seconds ?? 0
    }

    /// Opens of this limit started today.
    public func opens(for limitID: UUID) -> Int {
        entries.first { $0.limitID == limitID }?.opens ?? 0
    }

    var isEmpty: Bool {
        entries.isEmpty
    }

    mutating func setSeconds(_ seconds: TimeInterval, for limitID: UUID) {
        if let index = entries.firstIndex(where: { $0.limitID == limitID }) {
            entries[index].seconds = seconds
        } else {
            entries.append(Entry(limitID: limitID, seconds: seconds, opens: 0))
        }
    }

    /// Counts one more open of this limit today.
    mutating func addOpen(for limitID: UUID) {
        if let index = entries.firstIndex(where: { $0.limitID == limitID }) {
            entries[index].opens += 1
        } else {
            entries.append(Entry(limitID: limitID, seconds: 0, opens: 1))
        }
    }

    /// Drops the usage of every limit that is not among `limitIDs`.
    mutating func keepOnly(_ limitIDs: Set<UUID>) {
        entries.removeAll { !limitIDs.contains($0.limitID) }
    }
}

extension DailyUsage.Entry {
    private enum CodingKeys: String, CodingKey {
        case limitID
        case seconds
        case opens
    }

    /// Written by hand (in an extension, so the memberwise initializer stays) so that an entry
    /// saved before opens existed loads with none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        limitID = try container.decode(UUID.self, forKey: .limitID)
        seconds = try container.decode(TimeInterval.self, forKey: .seconds)
        // A file from before opens: none started.
        opens = try container.decodeIfPresent(Int.self, forKey: .opens) ?? 0
    }
}
