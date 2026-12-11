/// The session lengths offered with one click, in seconds: 25 min, 50 min and 1 h 30. The
/// Now screen, the preset editor and the menu bar panel (with no presets saved) offer the
/// same three.
enum SessionLengths {
    /// The length the Now screen starts with chosen.
    static let defaultDuration: Double = 50 * 60
    static let durations: [Double] = [25 * 60, defaultDuration, 90 * 60]
}
