import BastionCore

/// What the New list sheet holds before anything exists: the starter it begins from, the
/// name, and which of the starter's sites are ticked. Unticking is free, because nothing is
/// blocked until Create list.
struct NewListDraft: Equatable {
    /// The starter's id, or `nil` for Empty.
    var starterID: String?
    var name: String
    /// `true` once the person typed in the name field. Until then the name follows the
    /// starter ("Social 2"); after, choosing another starter keeps what they typed.
    var nameIsTyped = false
    /// The main domains of the ticked sites (`StarterSite.id`).
    var ticked: Set<Domain>

    /// Starts from the first starter, every site ticked, with the name it will really get;
    /// from Empty when the catalog has no starters.
    init(catalog: StarterCatalog, lists: [BlockList]) {
        self.init(starter: catalog.starters.first, lists: lists)
    }

    init(starter: StarterList?, lists: [BlockList]) {
        starterID = starter?.id
        name = starter.map { PolicyLimits.availableListName(for: $0.name, among: lists) } ?? ""
        ticked = Set(starter?.sites.map(\.id) ?? [])
    }

    /// Another starter chosen: every one of its sites ticked, and its name unless the person
    /// typed one.
    mutating func choose(_ starter: StarterList?, lists: [BlockList]) {
        let fresh = NewListDraft(starter: starter, lists: lists)
        starterID = fresh.starterID
        ticked = fresh.ticked
        if !nameIsTyped {
            name = fresh.name
        }
    }
}
