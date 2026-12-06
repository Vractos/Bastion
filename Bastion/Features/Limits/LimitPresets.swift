/// The daily budgets offered with one click in the limit editor, in minutes.
enum LimitPresets {
    /// The budget a new limit starts with.
    static let defaultMinutes = 30
    static let minutes = [15, defaultMinutes, 45, 60]
}
