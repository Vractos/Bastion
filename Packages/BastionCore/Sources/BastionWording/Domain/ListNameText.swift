import BastionCore

/// Why a list name is refused, in the words rename and New list both show. The rule itself
/// is `PolicyLimits.listNameProblem(of:among:renaming:)`, the one the daemon decides by.
public enum ListNameText {
    /// Every editor's refusal of a name over `PolicyLimits.maximumNameLength`.
    static let nameTooLong = "That name is too long."

    public static func reason(for problem: ListNameProblem, lists: [BlockList]) -> String {
        switch problem {
        case .missing:
            return "Give the list a name."
        case .tooLong:
            return nameTooLong
        case .taken(let listID):
            // Named as the other list writes it, which may differ in case and spacing.
            guard let holder = lists.first(where: { $0.id == listID }) else {
                return "There’s already a list with that name."
            }
            return "There’s already a list called \(holder.name)."
        }
    }
}
