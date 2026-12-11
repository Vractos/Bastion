import BastionCore
import BastionWording
import SwiftUI

/// The idle Now screen: pick a duration, lists and sites, and strictness, then start. A
/// session preset fills them all in at once.
struct StartSessionView: View {
    let lists: [BlockList]
    let cooldowns: Cooldowns

    @Environment(AppModel.self) private var model
    @State private var duration = SessionLengths.defaultDuration
    @State private var selectedListIDs: Set<UUID>
    /// The session's sites of its own, in the order they were added.
    @State private var addedRules: [DomainRule]
    /// The site being typed in the picker; Start adds it.
    @State private var siteEntry: SiteEntry
    @State private var strictness = SessionStrictness.normal
    /// The preset the choice was filled in from; it stays chosen when the choice is changed.
    @State private var chosenPresetID: UUID?
    @State private var presetEditing: PresetEditing?

    /// - Parameters:
    ///   - initiallyChosen: the lists chosen when the view first appears. None in the app;
    ///     the preview renderer draws the screen with some chosen.
    ///   - initiallyAddedRules: the same for the sites of its own.
    ///   - initialSiteText: the same for a site being typed; `nil` leaves the field closed.
    init(
        lists: [BlockList], cooldowns: Cooldowns, initiallyChosen: Set<UUID> = [],
        initiallyAddedRules: [DomainRule] = [], initialSiteText: String? = nil
    ) {
        self.lists = lists
        self.cooldowns = cooldowns
        _selectedListIDs = State(initialValue: initiallyChosen)
        _addedRules = State(initialValue: initiallyAddedRules)
        _siteEntry = State(initialValue: SiteEntry(text: initialSiteText))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            durationGroup
            listsGroup
            strictnessGroup
            startRow
        }
        .sheet(item: $presetEditing) { editing in
            PresetEditor(editing: editing, lists: lists) { saved in
                if editing.isNew {
                    chosenPresetID = saved.id
                }
            }
            .environment(model)
        }
        // A Locked preset chosen in the menu bar panel is started from here, where its
        // strictness is in plain sight.
        .onChange(of: model.presets.presetToConfirm, initial: true) {
            if let preset = model.presets.takePresetToConfirm() {
                choose(preset)
            }
        }
    }

    // MARK: - Duration

    private var durationGroup: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    SectionLabel("Focus session")
                    Spacer(minLength: 0)
                    presetMenu
                }
                .frame(height: 24)
                CountdownNumeral(seconds: duration, size: 88, lineHeight: 92)
            }
            SessionLengthPicker(duration: $duration)
        }
    }

    // MARK: - Presets

    private var chosenPreset: SessionPreset? {
        chosenPresetID.flatMap(model.presets.preset(id:))
    }

    private var presetMenu: some View {
        PresetMenu(
            presets: model.presets.presets,
            chosen: chosenPreset,
            isChanged: chosenPreset.map {
                !$0.matches(listIDs: chosenListIDs, rules: addedRules, duration: duration, strictness: strictness)
            } ?? false,
            canSaveChoice: !NamedSelection.choosesNothing(listIDs: chosenListIDs, rules: addedRules),
            choose: choose,
            saveChanges: saveChangesToChosenPreset,
            saveAsNew: {
                presetEditing = PresetEditing(preset: choiceAsPreset(id: UUID(), name: ""), isNew: true)
            },
            edit: { presetEditing = PresetEditing(preset: $0, isNew: false) }
        )
    }

    /// Fills the choice in from `preset`, or leaves it as it is and forgets the preset.
    private func choose(_ preset: SessionPreset?) {
        chosenPresetID = preset?.id
        guard let preset else {
            return
        }
        selectedListIDs = preset.listIDs.intersection(lists.map(\.id))
        addedRules = preset.rules
        duration = preset.duration
        strictness = preset.strictness
    }

    private func choiceAsPreset(id: UUID, name: String, focusName: String? = nil) -> SessionPreset {
        SessionPreset(
            id: id, name: name, listIDs: chosenListIDs, rules: addedRules, duration: duration, strictness: strictness,
            focusName: focusName
        )
    }

    private func saveChangesToChosenPreset() {
        guard let chosen = chosenPreset else {
            return
        }
        model.presets.save(choiceAsPreset(id: chosen.id, name: chosen.name, focusName: chosen.focusName))
    }

    // MARK: - Lists and sites

    private var listsGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupLabel("Block during this session")
            ListsAndSitesPicker(
                lists: lists, listIDs: $selectedListIDs, rules: $addedRules, caption: selectionSummary,
                entry: $siteEntry
            )
        }
    }

    /// The chosen lists that still exist.
    ///
    /// Gotcha: `selectedListIDs` keeps the identifier of a list that was deleted while it was
    /// chosen. Counting those, Start would be enabled with nothing real chosen and the
    /// daemon would refuse the session.
    private var chosenListIDs: Set<UUID> {
        selectedListIDs.intersection(lists.map(\.id))
    }

    private var selectionSummary: String {
        SelectionText.session(lists: lists.chosen(selectedListIDs), extraRules: addedRules)
    }

    /// Counts the site being typed, which Start adds.
    private var hasSomethingToBlock: Bool {
        let rules = siteEntry.rules(addingTo: addedRules, chosenLists: lists.chosen(selectedListIDs))
        return !NamedSelection.choosesNothing(listIDs: chosenListIDs, rules: rules)
    }

    // MARK: - Strictness

    private var strictnessGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupLabel("Strictness")
            StrictnessPicker(strictness: $strictness)
            Text(strictnessExplanation)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
        }
    }

    private var strictnessExplanation: String {
        switch strictness {
        case .locked:
            return "Cannot be ended until the timer runs out."
        case .normal:
            return CooldownText.normalSessionNote(endEarlyWait: cooldowns.endEarlyWait)
        }
    }

    // MARK: - Start

    private var startRow: some View {
        HStack(spacing: 16) {
            Button(action: start) {
                Text(strictness == .locked ? "Start locked session" : "Start session")
                    // Gotcha: the system's largest glass button is 36 pt high with 18 pt
                    // beside its label; this one is 40 pt with 22 pt.
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
            }
            .primaryGlassButton()
            .disabled(!hasSomethingToBlock)
            // Redrawn each minute so the end time stays true while the screen sits open.
            TimelineView(.everyMinute) { context in
                Text("Ends at \(context.date.addingTimeInterval(duration).clockTime())")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
        }
        .padding(.top, 8)
    }

    /// Gotcha: a typed site is added first, and text that cannot be added stops the start.
    /// A locked session could not be given the site afterwards.
    private func start() {
        guard siteEntry.commit(into: &addedRules, chosenLists: lists.chosen(selectedListIDs)) else {
            return
        }
        let request = DaemonRequest.startSessionWithSites(
            listIDs: chosenListIDs, rules: addedRules, duration: duration, strictness: strictness
        )
        let presetID = chosenPresetID
        Task { await model.startSession(request, fromPreset: presetID) }
    }
}
