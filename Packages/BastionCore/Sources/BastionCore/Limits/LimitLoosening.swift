/// Why an edit of a daily limit blocks less, so it waits out the cooldown as a whole: the first
/// that applies, in case order. The app words its notes from this, never from a comparison of its own.
public enum LimitLoosening: Sendable, Equatable {
    /// The new subject does not name every list and every site of its own that the old one named.
    case dropsSites
    /// Time a day switched to opens a day, or opens a day to time a day. Waits both ways on
    /// purpose: neither kind is simply more than the other.
    case changesKind
    /// More minutes a day.
    case raisesMinutes
    /// More opens a day, longer opens, or a shorter gap between them.
    case raisesOpens
}
