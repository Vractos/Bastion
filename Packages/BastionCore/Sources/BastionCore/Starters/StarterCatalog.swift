import Foundation

/// The starter lists Bastion ships with, read from `Bastion/Resources/starter-lists.json` in
/// the app bundle (`init(data:)` in `StarterCatalog+File.swift`). Starters and suggestions
/// both come from it. The app only reads it; the daemon never does.
public struct StarterCatalog: Sendable, Equatable {
    /// In the file's order, which is the order New list shows them in.
    public let starters: [StarterList]

    public init(starters: [StarterList]) {
        self.starters = starters
    }

    public func starter(id: String) -> StarterList? {
        starters.first { $0.id == id }
    }

    /// The category a list made before suggestions existed gets, once, from its name: the
    /// starter with the same name, letter case and spaces ignored, also with a number after
    /// it ("Social 2", "video3"). "Social media" matches nothing. `nil` means None.
    public func category(forListNamed name: String) -> StarterList? {
        let key = PolicyLimits.nameComparisonKey(name)
        var withoutNumber = Substring(key)
        while let last = withoutNumber.last, last.isASCII, last.isNumber {
            withoutNumber.removeLast()
        }
        return starters.first { starter in
            let starterKey = PolicyLimits.nameComparisonKey(starter.name)
            return starterKey == key || starterKey == withoutNumber
        }
    }
}
