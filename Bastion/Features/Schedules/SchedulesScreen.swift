import BastionCore
import BastionWording
import SwiftUI

/// The Schedules screen: what is active now and what comes next, then every schedule with
/// its hours drawn over a line of the day.
struct SchedulesScreen: View {
    @Environment(AppModel.self) private var model
    @State private var editorSubject: EditorSubject<Schedule>?
    /// The time the texts are worded for ("until", "starts today at", "next").
    @State private var now = Date.now

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content(at: WeekMoment(date: now, timeZone: .current))
            Text(footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                // Gotcha: no `fixedSize` here. Asked for its smallest size, a text that may
                // not be cut wraps to one letter a line, and the window could no longer be
                // as low as its other screens. The rows above give way instead.
                .padding(.top, 16)
        }
        .toolbar {
            NewItemToolbarItem("New schedule", help: "Create a schedule") { editorSubject = .new }
        }
        // A task and not a `TimelineView`: the whole screen depends on the minute.
        .task { await keepTime() }
        .sheet(item: $editorSubject) { subject in
            ScheduleEditor(subject: subject, lists: model.lists, looseningCooldown: model.cooldowns.loosening)
                .environment(model)
        }
    }

    /// Moves `now` on at the start of every minute, for as long as the screen is shown.
    private func keepTime() async {
        while !Task.isCancelled {
            now = .now
            let secondsIntoMinute = now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            do {
                try await Task.sleep(for: .seconds(60 - secondsIntoMinute + 0.05))
            } catch {
                // Cancelled: the screen went away.
                return
            }
        }
    }

    private func content(at moment: WeekMoment) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SchedulesSummary(schedules: model.schedules, activeScheduleIDs: model.activeScheduleIDs, moment: moment)
            .padding(.bottom, 28)
            // The rows scroll, because nothing limits how many schedules there are short
            // of the daemon's own maximum.
            RowsScrollView {
                let statusWidth = ScheduleText.statusColumnWidth
                ForEach(model.schedules) { schedule in
                    row(for: schedule, at: moment, statusWidth: statusWidth)
                }
            }
        }
    }

    private func row(for schedule: Schedule, at moment: WeekMoment, statusWidth: CGFloat) -> some View {
        ScheduleRow(
            schedule: schedule,
            lists: model.lists,
            isActive: model.activeScheduleIDs.contains(schedule.id),
            moment: moment,
            // Only a shortening or the deletion of a schedule is ever queued.
            pendingChange: model.pendingChange(about: .schedule(scheduleID: schedule.id)),
            isLast: schedule.id == model.schedules.last?.id,
            statusWidth: statusWidth,
            edit: { editorSubject = .existing(schedule) },
            keep: { model.cancel($0) }
        )
    }

    private var footnote: String {
        CooldownText.schedulesFootnote(looseningCooldown: model.cooldowns.loosening)
    }
}
