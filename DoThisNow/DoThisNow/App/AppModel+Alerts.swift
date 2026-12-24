import Foundation
import DoThisNowKit

/// Heads-ups, outings and the "End timer" button on timer alerts.
extension AppModel {
    // MARK: Heads-ups

    /// Saves or removes the heads-up set in a task or event form.
    func saveHeadsUp(_ draft: HeadsUpDraft, ref: HeadsUp.Ref, refID: String, title: String) {
        guard draft.on else {
            if state.headsUp(for: ref, refID) != nil {
                state.setHeadsUp(nil, for: ref, refID)
                commit()
            }
            return
        }
        let parts = calendar.dateComponents([.hour, .minute], from: draft.time)
        var item = state.headsUp(for: ref, refID)
            ?? HeadsUp(ref: ref, refID: refID, title: title, day: today, start: 0)
        item.title = title
        item.warn = draft.warn
        item.day = CalendarDay(draft.date, calendar: calendar)
        item.start = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        state.setHeadsUp(item, for: ref, refID)
        Notifier.requestPermission()
        commit()
    }

    /// The heads-ups counting down right now.
    var countingHeadsUps: [HeadsUpWindow] {
        state.headsUpWindows(calendar: calendar).filter { $0.isCounting(at: Date()) }
    }

    func dismissHeadsUp(_ id: String) {
        state.headsUps.removeAll { $0.id == id }
        commit()
    }

    // MARK: Timer alerts

    /// "End timer" on an alert: saves the time without marking anything done.
    func endAlertedTimer(_ kind: String?) {
        if kind == "track" {
            state.stopTimer(at: Date())
            commit()
        } else if state.active != nil {
            endSession(finished: false)
        }
    }

    // MARK: Outings

    func outingID(of pick: Candidate) -> String? {
        Engine.outingID(from: pick.id)
    }

    func startOutingPick(_ pick: Candidate) {
        startSession(tasks: [], title: pick.title, minutes: pick.minutes)
        state.active?.ref = SourceRef(.inbox, pick.id)
        commit()
    }

    func markOutingDone(_ pick: Candidate, id: String) {
        state.updateOuting(id) { $0.lastDone = Date() }
        refreshPicks()
        commit()
        show("Nice. “\(pick.title)” is logged")
    }

    func snoozeOuting(_ id: String, until date: Date) {
        state.updateOuting(id) { $0.snoozeUntil = date }
        refreshPicks()
        commit()
        show("I’ll bring it back \(formats.when(date, now: Date()))")
    }

    /// Called just before a session ends: remembers when you last went.
    func logOutingSession(finished: Bool, at date: Date) {
        guard finished, let ref = state.active?.ref, ref.source == .inbox,
              let id = Engine.outingID(from: ref.id) else { return }
        state.updateOuting(id) { $0.lastDone = date }
    }

    func save(_ outing: Outing) {
        state.saveOuting(outing)
        commit()
    }

    func deleteOuting(_ id: String) {
        state.deleteOuting(id)
        commit()
    }

    /// Sample outings for the CI screenshots.
    func loadOutingExample() {
        state.outings = [
            Outing(title: "Children’s museum", minutes: 120, goodInRain: true, company: [.boys, .family]),
            Outing(title: "Library story time", minutes: 60, goodInRain: true, company: [.boys]),
            Outing(title: "Creek walk", minutes: 45, company: [.boys, .family, .me]),
        ]
    }
}
