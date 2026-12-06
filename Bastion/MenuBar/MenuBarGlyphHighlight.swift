import Observation

/// Lights the menu bar item for a moment: its door fills, as during a session. Onboarding's
/// last step does it once the window has flown into the item (`MenuBarFlight`), so the
/// person sees where Bastion went. `MenuBarLabel` reads it.
@Observable
final class MenuBarGlyphHighlight {
    static let shared = MenuBarGlyphHighlight()

    /// How long the door stays filled.
    private static let duration = Duration.seconds(0.8)

    /// Whether the item shows the solid door now, whatever the session.
    private(set) var isLit = false

    /// Counts the flashes, so an earlier one that ends does not put out a later one.
    @ObservationIgnored private var flashes = 0

    private init() {}

    /// Fills the door for 0.8 s.
    func flash() {
        flashes += 1
        let current = flashes
        isLit = true
        Task { [weak self] in
            do {
                try await Task.sleep(for: MenuBarGlyphHighlight.duration)
            } catch {
                // Only cancellation ends the wait early, and the door still has to go dark.
            }
            guard let self, self.flashes == current else {
                return
            }
            self.isLit = false
        }
    }
}
