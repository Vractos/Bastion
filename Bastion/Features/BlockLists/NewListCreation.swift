import BastionCore
import Foundation
import Observation

/// Creates a list with the ticked sites on it in one request (`addListWithRules`). It blocks
/// more, so it is instant, and the daemon carries it out whole or not at all: the list never
/// exists with only some of its sites.
///
/// Gotcha: nothing is sent while the request is on its way, so a second Return cannot create
/// the list twice; and the sheet cannot be closed then (`NewListSheet`), or a failure after
/// it closed would be shown nowhere.
@Observable
final class NewListCreation {
    /// An `addListWithRules` that may have been carried out although it did not say so: its
    /// answer never came (a timeout), or a retry was refused because the name is taken.
    /// Holds the lists that existed before the first attempt, so the list can be taken over
    /// once the snapshot shows it (`PolicyLimits.listCreated`).
    private struct UnconfirmedAttempt {
        let name: String
        let earlierListIDs: Set<UUID>
    }

    /// Why the list could not be created.
    private(set) var failure: ActionFailure?
    private(set) var isSending = false
    @ObservationIgnored private var unconfirmed: UnconfirmedAttempt?

    init() {}

    /// Creates the list with every ticked site, then hands it to `takeOver`, which files it,
    /// opens it and closes the sheet.
    func run(
        name: String, sites: [StarterSite], model: AppModel, takeOver: @escaping (BlockList) -> Void
    ) {
        guard !isSending else {
            return
        }
        isSending = true
        Task {
            defer { isSending = false }
            if let earlier = unconfirmedList(in: model.lists) {
                takeOverEarlier(earlier, sites: sites, model: model, takeOver: takeOver)
                return
            }
            let created = await createdList(
                named: name, rules: StarterSite.rules(forNewListOf: sites), model: model
            )
            if let created {
                settle()
                takeOver(created)
            }
        }
    }

    /// Called whenever the lists change while the sheet is open: once an unconfirmed
    /// request turns out to have created the list, the sheet takes it over and closes.
    func takeOverIfCreated(
        lists: [BlockList], sites: [StarterSite], model: AppModel, takeOver: (BlockList) -> Void
    ) {
        guard !isSending, let list = unconfirmedList(in: lists) else {
            return
        }
        takeOverEarlier(list, sites: sites, model: model, takeOver: takeOver)
    }

    /// Takes over the list an unconfirmed attempt made. The daemon made it in one go with the
    /// sites ticked then, but more may have been ticked since: those are sent in one
    /// `addRules`.
    ///
    /// Gotcha: the sheet closes without waiting for that answer, so its failure goes to
    /// `AppModel.failure`, which the main window under the sheet shows as an alert.
    private func takeOverEarlier(
        _ list: BlockList, sites: [StarterSite], model: AppModel, takeOver: (BlockList) -> Void
    ) {
        settle()
        takeOver(list)
        let missing = StarterSite.rulesToAdd(sites, toListWith: list.rules)
        guard !missing.isEmpty else {
            return
        }
        Task {
            await model.perform(.submit(change: .addRules(rules: missing, to: .list(listID: list.id))))
        }
    }

    /// The list the request made. `nil` when there is none (yet).
    private func createdList(named name: String, rules: [DomainRule], model: AppModel) async -> BlockList? {
        let lists = model.lists
        let attempt = unconfirmed ?? UnconfirmedAttempt(name: name, earlierListIDs: Set(lists.map(\.id)))
        failure = await model.performReturningFailure(
            .submit(change: .addListWithRules(name: name, rules: rules))
        )
        switch failure {
        case nil:
            break
        case .unanswered, .refused(.nameTaken):
            // Gotcha: a timed-out request may still have been carried out; the next snapshot
            // can show the list (`takeOverIfCreated`).
            unconfirmed = attempt
            return nil
        case .refused:
            return nil
        }
        // Names are unique, so the new list is the one with this name.
        guard let created = PolicyLimits.listCreated(
            named: name, in: model.lists, notAmong: attempt.earlierListIDs
        ) else {
            unconfirmed = attempt
            failure = .unanswered(
                explanation: "The list was created, but Bastion could not find it. Look for it under Lists."
            )
            return nil
        }
        return created
    }

    private func unconfirmedList(in lists: [BlockList]) -> BlockList? {
        guard let unconfirmed else {
            return nil
        }
        return PolicyLimits.listCreated(named: unconfirmed.name, in: lists, notAmong: unconfirmed.earlierListIDs)
    }

    /// The list is there: nothing is left unconfirmed, and nothing failed.
    private func settle() {
        unconfirmed = nil
        failure = nil
    }
}
