/// What a change would do to how much is blocked. Decides whether it applies now or waits.
enum ChangeEffect {
    case blocksMore
    case blocksLess
    /// Changes something that does not affect blocking, such as a list's name.
    case neutral
    /// The configuration already looks like this.
    case unchanged
}
