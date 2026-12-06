import Foundation

/// The site being typed in the Lists and sites picker: its text, and what Return, Esc and the
/// screen's own button (Start, Create, Save) do with it. App only.
///
/// Gotcha: the screen owns it, not the picker. A site typed but not confirmed with Return
/// would otherwise be dropped by Start or Save without a word, and a locked session would run
/// to its end without it. So the button counts the typed site (`rules(addingTo:chosenLists:)`)
/// and commits it before it sends anything (`commit(into:chosenLists:)`).
public struct SiteEntry: Sendable, Equatable {
    /// What the typed text amounts to.
    public enum Outcome: Sendable, Equatable {
        case empty
        /// A site to add, with its subdomains.
        case new(DomainRule)
        /// Already added, or in a chosen list: there is nothing to add.
        case covered(ExtraSiteCoverage, domain: Domain)
        /// Not a site address.
        case invalid
        /// A new site, and the choice can hold no more.
        case atCap
    }

    /// The text in the field. An edit takes back the refusal of the text before it.
    public var text: String {
        didSet {
            if text != oldValue {
                isRejected = false
            }
        }
    }
    /// Whether the field is open.
    public private(set) var isTyping: Bool
    /// Whether the text as it is now was refused.
    public private(set) var isRejected = false
    /// How many times a text was refused, so every refusal can be announced, also the second
    /// one of the same text.
    public private(set) var rejections = 0

    /// - Parameter text: starts with the field open and this text in it; `nil` starts closed.
    public init(text: String? = nil) {
        self.text = text ?? ""
        isTyping = text != nil
    }

    /// - Parameters:
    ///   - chosenLists: the chosen lists in the user's order.
    ///   - added: the sites already added.
    public func outcome(chosenLists: [BlockList], added: [DomainRule]) -> Outcome {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }
        guard let domain = Domain(userInput: text) else {
            return .invalid
        }
        let rule = DomainRule(domain: domain, scope: .includingSubdomains)
        let coverage = ExtraSiteCoverage.of(rule, chosenLists: chosenLists, added: added)
        guard coverage == .new else {
            return .covered(coverage, domain: rule.domain)
        }
        return SiteEntry.isFull(added) ? .atCap : .new(rule)
    }

    /// Whether a choice with these sites of its own can hold no more.
    public static func isFull(_ added: [DomainRule]) -> Bool {
        added.count >= PolicyLimits.maximumRulesPerChange
    }

    /// The sites as the button would send them: those added, and the typed one if it is new.
    public func rules(addingTo added: [DomainRule], chosenLists: [BlockList]) -> [DomainRule] {
        guard case .new(let rule) = outcome(chosenLists: chosenLists, added: added) else {
            return added
        }
        return added + [rule]
    }

    /// "+ Site" was clicked.
    public mutating func open() {
        isTyping = true
    }

    /// Return: a new site is added and the field empties for the next one. A covered site
    /// leaves the field and its text as they are; a text that cannot be added is refused.
    public mutating func submit(into added: inout [DomainRule], chosenLists: [BlockList]) {
        _ = take(into: &added, chosenLists: chosenLists)
    }

    /// The screen's button: adds a new site, closes the field and answers `true`. Answers
    /// `false` for a text that cannot be added, which stays in the field, refused: the screen
    /// must then send nothing, or the site would be lost.
    public mutating func commit(into added: inout [DomainRule], chosenLists: [BlockList]) -> Bool {
        guard take(into: &added, chosenLists: chosenLists) else {
            return false
        }
        cancel()
        return true
    }

    /// Adds a new site and empties the text, or refuses a text that cannot be added and
    /// answers `false`.
    private mutating func take(into added: inout [DomainRule], chosenLists: [BlockList]) -> Bool {
        switch outcome(chosenLists: chosenLists, added: added) {
        case .empty, .covered:
            return true
        case .new(let rule):
            added.append(rule)
            text = ""
            return true
        case .invalid, .atCap:
            isRejected = true
            rejections += 1
            return false
        }
    }

    /// Esc: the text goes and the field closes.
    public mutating func cancel() {
        text = ""
        isRejected = false
        isTyping = false
    }
}
