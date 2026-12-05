import Foundation
import DoThisNowKit

/// Work and personal tasks. The filtering itself lives in the Kit
/// (`WorkLife.swift`): `Engine.init` scopes its state, so anything read
/// through `engine` or `visible` already leaves out what's hidden right now.
extension AppModel {
    /// The saved state as it shows right now: outside work hours, no work
    /// tasks; inside them, what the quick filter picks. For reading only.
    var visible: PlannerState {
        engine.state
    }

    /// The split is on and it's work hours.
    var isWorkTime: Bool {
        state.workLife.on && state.isWorkTime(at: now, calendar: calendar)
    }

    /// Any task counts as Work, so the quick filter is worth showing.
    var hasWorkTasks: Bool {
        state.workLife.on && state.activeTasks.contains { state.area(of: $0) == .work }
    }

    /// "Personal only until tomorrow at 8:00 AM", or when work hours end.
    var workChangeText: String? {
        guard state.workLife.on, let change = state.nextWorkChange(after: now, calendar: calendar) else { return nil }
        let when = formats.when(change, now: now)
        return isWorkTime ? "Work hours end \(when)" : "Personal tasks only until \(when)"
    }

    func setAreaFilter(_ filter: AreaFilter) {
        state.workLife.filter = filter
        afterWorkLifeChange()
    }

    func setWorkLife(_ change: (inout WorkLifeSettings) -> Void) {
        change(&state.workLife)
        afterWorkLifeChange()
    }

    func setWorkList(_ listID: String, _ isWork: Bool) {
        setWorkLife { settings in
            settings.workLists.removeAll { $0 == listID }
            if isWork { settings.workLists.append(listID) }
        }
    }

    /// A holiday or sick day: no work block today, and no work tasks.
    func setDayOff(_ off: Bool) {
        state.updateDay(today) { $0.noWork = off }
        afterWorkLifeChange()
    }

    /// The days off you picked, today on.
    var daysOff: [CalendarDay] {
        state.daysOff(from: today)
    }

    /// Settings > Days off: exactly these days are off work, today on.
    func setDaysOff(_ picked: Set<CalendarDay>) {
        state.setDaysOff(picked, from: today)
        afterWorkLifeChange()
    }

    private func afterWorkLifeChange() {
        if nowStep == .pick { refreshPicks() }
        commit()
    }
}
