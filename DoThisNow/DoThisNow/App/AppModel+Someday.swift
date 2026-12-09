import SwiftUI
import DoThisNowKit

/// The Someday list: ideas you'd like to do one day, by your own categories
/// (Kit `Someday`). Quick-add lives on the Now tab, the list on the Tasks tab.
/// A Someday pick, session or block carries `Engine.somedayPrefix` + the
/// idea's id, so time spent counts against its category's daily limit.
extension AppModel {
    /// The idea behind a pick, a session ref or a block ref, if it is one.
    func somedayID(_ refID: String) -> String? {
        Engine.somedayID(from: refID)
    }

    func somedayID(of pick: Candidate) -> String? {
        pick.tasks.isEmpty ? Engine.somedayID(from: pick.id) : nil
    }

    func somedayRef(_ id: String) -> SourceRef {
        SourceRef(.inbox, Engine.somedayPrefix + id)
    }

    // MARK: The list

    /// Adds or saves an idea from the form.
    func saveSomeday(_ item: SomedayItem) {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        if state.someday.item(item.id) != nil {
            state.updateSomeday(item.id) { i in
                i.title = title
                i.categoryID = item.categoryID
                i.withWho = item.withWho.trimmingCharacters(in: .whitespacesAndNewlines)
                i.minutes = item.minutes
                i.notes = item.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            show("Saved")
        } else {
            var copy = item
            copy.title = title
            copy.withWho = item.withWho.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.notes = item.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.created = Date()
            state.someday.items.append(copy)
            show("Added to Someday: “\(title)”")
        }
        sheet = nil
        commit()
    }

    /// "Did it": off the list, and its time counts for today.
    func finishSomeday(_ id: String) {
        guard let item = state.someday.item(id) else { return }
        state.logSomeday(id, minutes: 0, finished: true, at: Date(), calendar: calendar)
        sheet = nil
        commit()
        show("Nice. “\(item.title)” is done")
    }

    /// "Let go": off the list for good.
    func letGoSomeday(_ id: String) {
        guard let item = state.someday.item(id) else { return }
        state.deleteSomeday(id)
        state.blocks.removeAll { $0.ref == somedayRef(id) && !$0.done }
        if !inCheckIn { sheet = nil }
        commit()
        show("Let go of “\(item.title)”")
    }

    func restoreSomeday(_ id: String) {
        state.restoreSomeday(id)
        commit()
    }

    /// The category boxes on "Tell me what to do".
    func toggleSomedayInclude(_ groupID: String) {
        state.toggleSomedayInclude(groupID)
        commit()
    }

    /// Saves the categories sheet. Ideas in a removed category become "Not sorted yet".
    func saveSomedayCategories(_ categories: [SomedayCategory]) {
        let kept = Set(categories.map(\.id))
        for old in state.someday.categories where !kept.contains(old.id) {
            state.removeSomedayCategory(old.id)
        }
        state.someday.categories = categories.compactMap { cat in
            let name = cat.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            var copy = cat
            copy.name = name
            copy.dailyLimit = max(0, cat.dailyLimit)
            return copy
        }
        sheet = nil
        commit()
        show("Categories saved")
    }

    // MARK: Put on my day

    /// The monthly check-in stays open while you go through it.
    private var inCheckIn: Bool {
        if case .somedayCheckIn = sheet { return true }
        return false
    }

    /// Puts an idea in the first open gap today that fits it, or tomorrow's.
    /// From the monthly check-in it stays there; otherwise the Day opens.
    func putSomedayOnDay(_ id: String) {
        guard let item = state.someday.item(id) else { return }
        let minutes = item.length
        var day = today
        var start = openSlots(on: day, minutes: minutes, limit: 1).first
        if start == nil {
            day = today.adding(days: 1, calendar: calendar)
            start = openSlots(on: day, minutes: minutes, limit: 1).first
        }
        guard let start else {
            show("No gap that long today or tomorrow")
            return
        }
        state.blocks.append(TimeBlock(ref: somedayRef(id), title: item.title, day: day, start: start, minutes: minutes))
        if !inCheckIn {
            sheet = nil
            dayShown = day
            dayPage = .timeline
            tab = .day
            scrollDayToNow = true
        }
        commit()
        show("“\(item.title)” \(day == today ? "today" : "tomorrow") at \(formats.time(day, Double(start)))")
    }

    // MARK: The "Do this." card

    func startSomedayPick(_ pick: Candidate) {
        startSession(tasks: [], title: pick.title, minutes: pick.minutes)
        state.active?.ref = SourceRef(.inbox, pick.id)
        commit()
    }

    func markSomedayDone(_ pick: Candidate, id: String) {
        state.logSomeday(id, minutes: pick.minutes, finished: true, at: Date(), calendar: calendar)
        refreshPicks()
        commit()
        show("Nice. “\(pick.title)” is done")
    }

    func snoozeSomeday(_ id: String, until date: Date) {
        state.updateSomeday(id) { $0.snoozeUntil = date }
        refreshPicks()
        commit()
        show("I’ll bring it back \(formats.when(date, now: Date()))")
    }

    /// Called just before a session ends: counts a Someday session's time.
    func logSomedaySession(finished: Bool, at date: Date) {
        guard let session = state.active, let ref = session.ref, ref.source == .inbox,
              let id = somedayID(ref.id) else { return }
        let minutes = max(1, Int((session.elapsed(at: date) / 60).rounded()))
        state.logSomeday(id, minutes: minutes, finished: finished, at: date, calendar: calendar)
    }

    /// A Someday block ticked off on the Day.
    func completeSomedayBlock(_ ref: SourceRef, minutes: Int) -> Bool {
        guard ref.source == .inbox, let id = somedayID(ref.id) else { return false }
        state.logSomeday(id, minutes: minutes, finished: true, at: Date(), calendar: calendar)
        state.finishBlocks(for: ref)
        return true
    }

    // MARK: Monthly check-in

    var somedayCheckInDue: Bool {
        state.someday.checkInDue(today: today, calendar: calendar)
    }

    func finishSomedayCheckIn() {
        state.someday.lastCheckIn = today
        sheet = nil
        commit()
        show("Checked in. See you next month")
    }

    // MARK: Screenshots

    /// Sample ideas for the cloud screenshots.
    func loadSomedayExample() {
        let now = Date()
        state.addSomeday("Dinner at the new Thai place", categoryID: "social", withWho: "Julia", minutes: 90,
                         at: now.addingTimeInterval(-40 * 86_400))
        state.addSomeday("Game night with the neighbors", categoryID: "social", withWho: "the Parkers", minutes: 120,
                         at: now.addingTimeInterval(-35 * 86_400))
        state.addSomeday("Watch Dune: Part Two", categoryID: "leisure", minutes: 150, at: now.addingTimeInterval(-20 * 86_400))
        state.addSomeday("Read Project Hail Mary", categoryID: "leisure", at: now.addingTimeInterval(-10 * 86_400))
        state.addSomeday("Indianapolis Museum of Art", categoryID: "outings", withWho: "the kids", minutes: 180,
                         at: now.addingTimeInterval(-5 * 86_400))
        state.addSomeday("Try pickleball", at: now.addingTimeInterval(-2 * 86_400))
        state.someday.include = ["leisure", "social"]
        state.someday.used[today.key] = ["leisure": 30]
    }
}
