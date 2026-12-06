#if DEBUG
    import BastionCore
    import Foundation

    /// The preview model's last-session store: it holds the scene's lists and sites, which
    /// the menu bar's quick start reuses, and saves nothing to the app's defaults.
    struct FixedLastSessionListStore: LastSessionListStoring {
        let choice: LastSessionChoice

        init(listIDs: Set<UUID>, rules: [DomainRule] = []) {
            choice = LastSessionChoice(listIDs: listIDs, rules: rules)
        }

        func load() -> LastSessionChoice {
            choice
        }

        func save(_ choice: LastSessionChoice) {}
    }
#endif
