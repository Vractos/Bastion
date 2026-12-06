import Foundation

extension Array where Element == BlockList {
    /// The lists with these IDs, in this array's order (the user's own). The order matters:
    /// captions and `ExtraSiteCoverage` name the first list that matches.
    public func chosen(_ listIDs: Set<UUID>) -> [BlockList] {
        filter { listIDs.contains($0.id) }
    }
}
