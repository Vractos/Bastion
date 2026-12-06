import Foundation

/// What deleting one list will do, for the app's alert ("It has 6 sites, so deleting it
/// takes 24 hours. … After that, Work hours stops blocking these sites."). Worked out by
/// running `ListDeletion`, the functions the daemon's `apply(.deleteList)` runs, on the
/// snapshot the app has.
///
/// A running session is not affected: it keeps the copy of its lists it started with.
public struct ListDeletionConsequences: Sendable, Equatable {
    /// `true` when the list has sites: the deletion waits out the loosening cooldown, and
    /// until then the list blocks exactly as it does now.
    public let waitsForCooldown: Bool
    /// The schedules that use the list now and stop blocking its sites once it is gone, in
    /// the user's order.
    public let schedulesLosingList: [Schedule]
    /// Of those, the ones left with nothing to block ("Work hours will have no lists left.").
    /// A schedule that keeps sites of its own still blocks them.
    public let schedulesLeftWithoutLists: [Schedule]
    /// The daily limits deleted together with the list ("Its daily limit is deleted too.").
    public let deletedLimits: [DailyLimit]
    /// The daily limits that lose the list but stay, because they name other lists or sites
    /// of their own, in the user's order ("The “Mixed” limit keeps its other sites.").
    public let limitsLosingList: [DailyLimit]

    /// The consequences of deleting `list`, given today's schedules and limits (for the app,
    /// `snapshot.schedules` and `snapshot.limits.map(\.limit)`).
    public init(deleting list: BlockList, schedules: [Schedule], limits: [DailyLimit]) {
        waitsForCooldown = ListDeletion.blocksLess(deleting: list)
        var losing: [Schedule] = []
        var leftEmpty: [Schedule] = []
        for schedule in schedules {
            let after = ListDeletion.schedule(schedule.definition, afterDeleting: list.id)
            guard after != schedule.definition else {
                continue
            }
            losing.append(schedule)
            if after.choosesNothing {
                leftEmpty.append(schedule)
            }
        }
        schedulesLosingList = losing
        schedulesLeftWithoutLists = leftEmpty
        var deleted: [DailyLimit] = []
        var shrunk: [DailyLimit] = []
        for limit in limits {
            guard let after = ListDeletion.limit(limit.definition, afterDeleting: list.id) else {
                deleted.append(limit)
                continue
            }
            if after != limit.definition {
                shrunk.append(limit)
            }
        }
        deletedLimits = deleted
        limitsLosingList = shrunk
    }
}
