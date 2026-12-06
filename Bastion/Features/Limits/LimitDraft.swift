import BastionCore
import BastionWording
import Foundation

/// A daily limit while it is being edited: any combination of fields, valid or not.
struct LimitDraft: Equatable {
    /// How the limit hands out its sites, as the Allowance control shows it.
    enum AllowanceKind: Hashable {
        case timePerDay
        case opens
    }

    var name = ""
    var listIDs: Set<UUID> = []
    /// Sites the limit covers on its own. Typed ones always cover their subdomains; the ones
    /// it already had are kept as they are, never parsed again, so they keep their scope.
    var rules: [DomainRule] = []
    /// Minutes a day. Sent with an opens limit too, which keeps it (`LimitDefinition`).
    var minutes = LimitPresets.defaultMinutes
    var allowanceKind = AllowanceKind.timePerDay
    /// The opens fields. Each is kept while time a day shows, so switching back and forth
    /// loses nothing, as `minutes` is kept while opens show.
    var opensCount = OpensPresets.defaultCount
    var minutesEach = OpensPresets.defaultMinutesEach
    var gapMinutes = OpensPresets.defaultGap
    /// What the limit being edited covered, as it came from the daemon.
    private var originalSubject: LimitSubject?

    init() {}

    init(_ definition: LimitDefinition) {
        name = definition.name
        listIDs = definition.subject.listIDs
        rules = definition.subject.ownRules
        originalSubject = definition.subject
        minutes = definition.minutesPerDay
        switch definition.allowance {
        case .timePerDay:
            allowanceKind = .timePerDay
        case .opens(let count, let minutesEach, let gapMinutes):
            allowanceKind = .opens
            opensCount = count
            self.minutesEach = minutesEach
            self.gapMinutes = gapMinutes
        }
    }

    /// The limit as it would be sent. Only the lists among `lists` count: a list deleted
    /// while it was chosen is left out.
    func definition(keeping lists: [BlockList]) -> LimitDefinition {
        let chosen = listIDs.intersection(lists.map(\.id))
        let subject: LimitSubject
        // Gotcha: an untouched legacy `.site` or `.list` limit is sent back exactly as it
        // came. Rebuilt as `.listsAndSites` it would be another subject, so the editor would
        // not say "Nothing changed yet." and Save would stay enabled; a site saved without
        // its subdomains also keeps that scope.
        if let originalSubject, chosen == originalSubject.listIDs, rules == originalSubject.ownRules {
            subject = originalSubject
        } else {
            subject = .listsAndSites(listIDs: chosen, rules: rules)
        }
        return LimitDefinition(
            name: PolicyLimits.trimmedName(name), subject: subject, minutesPerDay: minutes, allowance: allowance
        )
    }

    /// The allowance as it would be sent. The minutes a day go with it either way, and are
    /// validated for both kinds (`LimitDefinition.problem`).
    private var allowance: LimitAllowance {
        switch allowanceKind {
        case .timePerDay:
            .timePerDay
        case .opens:
            .opens(count: opensCount, minutesEach: minutesEach, gapMinutes: gapMinutes)
        }
    }

    /// What is still missing, in words, or `nil` when the limit is complete. The check is
    /// `LimitDefinition.problem`, the one the daemon applies.
    func problem(keeping lists: [BlockList]) -> String? {
        definition(keeping: lists).problem.map(LimitText.reason(for:))
    }
}
