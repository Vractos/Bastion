import BastionCore
import BastionWording
import SwiftUI

/// The sheet that creates or edits a schedule: its name, lists and sites, days and hours. It says
/// before saving whether the edit applies at once or has to wait, and offers the deletion.
struct ScheduleEditor: View {
    let subject: EditorSubject<Schedule>
    let lists: [BlockList]
    let looseningCooldown: Double

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ScheduleDraft
    @State private var submission = ChangeSubmission()
    /// The site being typed in the picker; Create and Save add it. While it is typed, Return
    /// and Esc are the field's, not the sheet's.
    @State private var siteEntry = SiteEntry()
    @FocusState private var nameIsFocused: Bool

    init(subject: EditorSubject<Schedule>, lists: [BlockList], looseningCooldown: Double) {
        self.subject = subject
        self.lists = lists
        self.looseningCooldown = looseningCooldown
        _draft = State(initialValue: subject.item.map { ScheduleDraft($0.definition) } ?? ScheduleDraft())
    }

    var body: some View {
        EditorSheet(
            title: subject.item == nil ? "New schedule" : "Edit schedule",
            failure: submission.failure,
            note: note,
            deletion: subject.item.map { ("Delete schedule", deletionHelp(for: $0)) },
            canSave: canSave,
            suspendsShortcuts: siteEntry.isTyping,
            delete: deleteSchedule,
            save: save
        ) {
            nameField
            blocked
            EditorGroup("Days") { WeekdayChips(selection: $draft.weekdays) }
            hours
        }
        .onChange(of: draft) { submission.failure = nil }
        .onAppear { nameIsFocused = subject.item == nil }
    }

    // MARK: - Fields

    private var nameField: some View {
        EditorGroup("Name") {
            TextField("Name", text: $draft.name, prompt: Text("Work hours").foregroundStyle(Color.bastionTextTertiary))
                .labelsHidden()
                .boxedField()
                .focused($nameIsFocused)
        }
    }

    /// The lists and the sites of its own the schedule blocks.
    private var blocked: some View {
        EditorGroup("Block") {
            ListsAndSitesPicker(
                lists: lists, listIDs: $draft.listIDs, rules: $draft.rules, caption: blockedCaption,
                entry: $siteEntry
            )
        }
    }

    private var hours: some View {
        EditorGroup("Hours") {
            HStack(spacing: 10) {
                timePicker("Start", minute: $draft.startMinute)
                Text("to")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
                timePicker("End", minute: $draft.endMinute)
                Text(lengthText)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
                    .padding(.leading, 6)
            }
            Text(ScheduleText.explainer(of: draft.definition))
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func timePicker(_ title: String, minute: Binding<Int>) -> some View {
        let time = Binding<Date>(
            get: { ScheduleText.date(atMinute: minute.wrappedValue) },
            set: { minute.wrappedValue = ScheduleText.minuteOfDay(of: $0) }
        )
        return DatePicker(title, selection: time, displayedComponents: .hourAndMinute)
            .labelsHidden()
            .accessibilityLabel(title)
    }

    // MARK: - What saving will do

    /// The draft with the site being typed, as Create or Save would send it.
    private var draftToSave: ScheduleDraft {
        var draft = draft
        draft.rules = siteEntry.rules(addingTo: draft.rules, chosenLists: lists.chosen(draft.listIDs))
        return draft
    }

    /// What the chosen lists and sites add up to, the lists in the user's order.
    private var blockedCaption: String {
        SelectionText.subject(lists: draft.definition.lists(in: lists), extraRules: draft.rules)
    }

    private var lengthText: String {
        let definition = draft.definition
        guard definition.startMinute != definition.endMinute else {
            return ""
        }
        let length = DurationText.words(forDuration: Double(definition.lengthInMinutes) * 60)
        return definition.runsPastMidnight ? "\(length), into the next day" : length
    }

    private var note: String {
        let draft = draftToSave
        if let problem = draft.problem {
            return problem
        }
        guard let existing = subject.item else {
            return "It blocks as soon as its hours begin."
        }
        let definition = draft.definition
        if definition == existing.definition {
            return "Nothing changed yet."
        }
        return CooldownText.scheduleEditNote(
            from: existing.definition, to: definition, looseningCooldown: looseningCooldown
        )
    }

    private var canSave: Bool {
        let draft = draftToSave
        return draft.problem == nil && draft.definition != subject.item?.definition
    }

    // MARK: - Buttons

    /// A schedule that blocks nothing is deleted at once, like any change that is no loosening.
    private func deletionHelp(for schedule: Schedule) -> String {
        DurationText.deletionHelp(isInstant: schedule.definition.blocksNothing, cooldown: looseningCooldown)
    }

    private func deleteSchedule() {
        if let existing = subject.item {
            send(.deleteSchedule(scheduleID: existing.id))
        }
    }

    /// A typed site is added first; text that cannot be added keeps the sheet open.
    private func save() {
        guard siteEntry.commit(into: &draft.rules, chosenLists: lists.chosen(draft.listIDs)) else {
            return
        }
        if let existing = subject.item {
            send(.updateSchedule(scheduleID: existing.id, definition: draft.definition))
        } else {
            send(.addSchedule(definition: draft.definition))
        }
    }

    private func send(_ change: Change) {
        submission.send(change, with: model, then: dismiss)
    }
}
