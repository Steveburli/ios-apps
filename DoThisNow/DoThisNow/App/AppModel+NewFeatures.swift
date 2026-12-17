import SwiftUI
import CoreLocation
import DoThisNowKit

// The December 2026 additions (all app only): the daily sunlight check-in,
// quick capture and "Needs details", importing a note, "Plan tomorrow", and
// background stages and routines on the Day.

// MARK: Sunlight

extension AppModel {
    var outsideToday: Int {
        state.outsideMinutes(on: today, now: now, calendar: calendar)
    }

    /// Starts or stops the Outside timer from the sunlight card.
    func toggleOutside() {
        let id = state.ensureOutsideActivity(force: true)
        tapActivity(id)
    }

    /// "I was outside" for minutes you forgot to time.
    func logOutside(_ minutes: Int) {
        state.logOutside(minutes: minutes, on: today)
        commit()
        show("Counted \(minutes) min outside today")
    }

    func undoManualOutside() {
        state.clearManualOutside(on: today)
        commit()
    }

    /// Brings the sunlight card up to date: where you are (for sunrise and
    /// sunset), the Watch's daylight today, and drops away-from-home guesses
    /// the Watch already covered. Called with the other sources.
    func refreshSunlight() async {
        guard !Screenshots.isActive, state.settings.sunCheckIn else { return }
        var changed = false
        if state.sunHome == nil, PlaceWatcher.shared.status == .authorizedWhenInUse || PlaceWatcher.shared.isAlways {
            let finder = HereFinder()
            if let here = await finder.locate() {
                let spot = Coordinate(latitude: here.latitude, longitude: here.longitude)
                // Only a move of a few kilometers changes sunrise by a second or two.
                if state.sunlight.spot.map({ abs($0.latitude - spot.latitude) + abs($0.longitude - spot.longitude) > 0.05 }) ?? true {
                    state.sunlight.spot = spot
                    changed = true
                }
            }
        }
        if state.settings.sunWatch {
            let day = today
            let start = day.startDate(calendar: calendar)
            if let minutes = await SunHealth.shared.minutes(from: start, to: Date()), state.sunlight.watch[day.key] != minutes {
                state.sunlight.watch[day.key] = minutes
                changed = true
            }
            if await dropCoveredGuesses() { changed = true }
        }
        if changed { commit() }
    }

    /// A guess is only for time the Watch didn't count: drop any where it saw 5+ minutes of daylight.
    private func dropCoveredGuesses() async -> Bool {
        var dropped = false
        for guess in state.openSunGuesses(now: Date()) {
            if let seen = await SunHealth.shared.minutes(from: guess.start, to: guess.end), seen >= 5 {
                state.dropSunGuess(guess.id)
                dropped = true
            }
        }
        return dropped
    }

    /// "Were you outside?" on an away-from-home guess.
    func answerSunGuess(_ id: String, minutes: Int) {
        state.answerSunGuess(id, minutes: minutes)
        commit()
        show(minutes > 0 ? "Counted \(minutes) min outside" : "Not counted")
    }

    /// The phone left or reached home (from `placeCrossed`).
    func sunCrossed(_ placeID: String, _ crossing: PlaceCrossing, at time: Date) -> Bool {
        let changed = state.sunCrossed(placeID: placeID, crossing, at: time, calendar: calendar)
        if changed, crossing == .arrive, state.settings.sunWatch {
            Task {
                if await dropCoveredGuesses() { commit() }
            }
        }
        return changed
    }
}

// MARK: Quick capture

extension AppModel {
    func captureRaw(_ text: String) {
        guard let raw = state.captureRaw(text, at: Date()) else { return }
        sheet = nil
        commit()
        show("Saved “\(raw.text)”. Finish it later from Needs details.")
    }

    func confirmRaw(_ id: String, title: String, minutes: Int, tier: Int) {
        guard let task = state.confirmRaw(id, title: title, minutes: minutes, tier: tier, at: Date()) else { return }
        if state.rawTasks.isEmpty { sheet = nil }
        commit()
        show("Added “\(task.title)” to \(Tier.name(task.tier))")
    }

    func letGoRaw(_ id: String) {
        state.letGoRaw(id)
        if state.rawTasks.isEmpty { sheet = nil }
        commit()
    }
}

// MARK: Importing a note

extension AppModel {
    func importNote(_ lines: [NoteLine], into sourceID: String?, label: String, finish: [String]) {
        state.applyNoteImport(lines, into: sourceID, label: label, finish: finish, at: Date())
        pendingNoteText = nil
        sheet = nil
        commit()
        var parts = ["\(lines.count) task\(lines.count == 1 ? "" : "s") from the note"]
        if !finish.isEmpty { parts.append("\(finish.count) finished") }
        show(parts.joined(separator: ", "))
    }

    func putOffNoteNudge(_ id: String) {
        state.putOffNoteNudge(id, at: Date())
        commit()
    }

    func forgetNote(_ id: String) {
        state.forgetNote(id)
        commit()
        show("Stopped tracking that note. Its tasks stay.")
    }
}

// MARK: Plan tomorrow

extension AppModel {
    var tomorrow: CalendarDay { today.adding(days: 1, calendar: calendar) }

    /// Open tasks the bedtime session can sort: one-time tasks, not Someday,
    /// not already on tomorrow, through the work/personal filter.
    var tomorrowCandidates: [TaskItem] {
        let placed = Set(state.blocks.filter { $0.day == tomorrow }.map(\.ref))
        return visible.activeTasks
            .filter { $0.kind != .recurring && $0.tier < 4 && !placed.contains(SourceRef(.app, $0.id)) }
            .sorted { ($0.tier, $0.created) < ($1.tier, $1.created) }
    }

    /// The winner of a matchup moves up a tier.
    func winMatchup(_ winnerID: String) {
        state.updateTask(winnerID) { $0.tier = PlanTomorrow.promote($0.tier) }
        commit()
    }

    /// "Must do": up to Top priority.
    func markMustDo(_ id: String) {
        state.updateTask(id) { $0.tier = 1 }
        commit()
    }

    func tomorrowGaps() -> [TimeSpan] {
        engine.openGaps(on: tomorrow)
    }

    func estimateMinutes(_ task: TaskItem) -> Int {
        state.estimate(title: task.title, source: task.estimate).minutes
    }

    /// Puts the puzzle's pieces on tomorrow as blocks.
    func savePuzzle(_ placements: [PuzzlePlacement]) {
        for placement in placements {
            guard let task = state.task(placement.taskID) else { continue }
            state.removeFromQueues(SourceRef(.app, task.id).key)
            state.blocks.append(TimeBlock(ref: SourceRef(.app, task.id), title: task.title, day: tomorrow,
                                          start: placement.start, minutes: placement.minutes))
        }
        commit()
    }

    /// What didn't fit: tomorrow's "To place" queue, back to the Inbox (no
    /// change), or let go.
    func queueForTomorrow(_ id: String) {
        state.sendToDay(SourceRef(.app, id), tomorrow, today: today)
        commit()
    }

    func letGoTask(_ id: String) {
        state.updateTask(id) { $0.archived = true }
        commit()
    }
}

// MARK: Stages and routines

extension AppModel {
    private var commuteMinutes: Int {
        let commute = state.wake.commute
        return state.estimate(title: commute.title, activityID: commute.activityID, custom: commute.minutes).minutes
    }

    func stageClashes(on day: CalendarDay) -> [StageClash] {
        state.stageClashes(on: day, calendar: calendar)
    }

    /// The warning's words: "This cuts into your sleep (bed at 11:00 PM)".
    func clashMessage(_ clash: StageClash, on day: CalendarDay) -> String {
        let span = clash.stage
        switch span.kind {
        case .sleep:
            if span.start == 0 {
                return "This starts before you wake up at \(formats.time(day, Double(span.end)))."
            }
            return "This cuts into your sleep (bed at \(formats.time(day, Double(span.start))))."
        case .work:
            let commute = state.wake.commuteOn ? commuteMinutes : 0
            let leave = span.start - commute
            if clash.start < span.start, commute > 0 {
                return "You’d need to leave for work at \(formats.time(day, Double(leave)))."
            }
            return "This lands in work hours (\(formats.time(day, Double(span.start)))–\(formats.time(day, Double(span.end))))."
        case .travel, .other:
            return "This overlaps “\(span.title)” (\(formats.time(day, Double(span.start)))–\(formats.time(day, Double(span.end))))."
        }
    }

    /// One tap from the warning: move the block before or after the stage.
    func resolveClash(_ clash: StageClash, to minute: Int) {
        guard let block = state.block(clash.blockID) else { return }
        if block.chainID != nil {
            state.moveChain(of: block.id, to: minute)
        } else {
            state.blocks = reflowed(state.blocks, moving: block.id, to: minute, day: block.day)
        }
        commit()
        show("“\(block.title)” moved to \(formats.time(block.day, Double(state.block(block.id)?.start ?? minute)))")
    }

    func acceptClash(_ clash: StageClash) {
        state.acceptClash(clash.id)
        commit()
    }

    func saveStage(_ stage: Stage) {
        state.saveStage(stage)
        sheet = .stages(stage.day ?? dayShown)
        commit()
        show("Saved “\(stage.title)”")
    }

    func deleteStage(_ id: String) {
        state.deleteStage(id)
        commit()
    }

    func saveRoutine(_ routine: Routine) {
        state.saveRoutine(routine)
        sheet = .stages(dayShown)
        commit()
        show("Saved “\(routine.name)”")
    }

    func deleteRoutine(_ id: String) {
        state.deleteRoutine(id)
        commit()
    }

    /// Puts a routine on the day shown, in the first gap that fits it whole.
    func placeRoutine(_ id: String, on day: CalendarDay) {
        guard let routine = state.routine(id), routine.minutes > 0 else { return }
        guard let start = openSlots(on: day, minutes: routine.minutes, limit: 1).first else {
            show("No gap of \(TimeText.duration(routine.minutes)) left on this day")
            return
        }
        state.placeRoutine(id, on: day, at: start)
        sheet = nil
        dayShown = day
        dayPage = .timeline
        commit()
        show("“\(routine.name)” at \(formats.time(day, Double(start))), \(TimeText.duration(routine.minutes))")
    }

    /// Saves your Wake tab morning routine as a routine you can put on any day.
    func routineFromWake() {
        let steps = state.wake.routine.map { step in
            ChainStep(title: step.title,
                      minutes: state.estimate(title: step.title, activityID: step.activityID, custom: step.minutes).minutes)
        }
        guard !steps.isEmpty else {
            show("Add steps to your morning routine on the Wake tab first")
            return
        }
        let routine = Routine(name: "Morning routine", steps: steps)
        state.saveRoutine(routine)
        commit()
        show("Saved “Morning routine” with \(steps.count) steps")
    }

    func removeFromRoutine(_ blockID: String) {
        guard let block = state.block(blockID) else { return }
        state.removeFromChain(blockID)
        sheet = nil
        commit()
        show("Took “\(block.title)” out of \(block.chainName ?? "the routine")")
    }

    func unlinkRoutine(_ chainID: String) {
        state.unlinkChain(chainID)
        sheet = nil
        commit()
        show("The steps are separate blocks now")
    }

    /// After a block in a routine moved, the rest of the routine follows it.
    func followChain(_ blockID: String) {
        guard let block = state.block(blockID), block.chainID != nil else { return }
        state.moveChain(of: blockID, to: block.start)
    }
}

extension AppModel {
    /// The next open block on the same day that isn't already in this one's routine.
    func nextBlock(after blockID: String) -> TimeBlock? {
        guard let block = state.block(blockID) else { return nil }
        return state.blocks
            .filter { $0.day == block.day && !$0.done && $0.id != block.id && $0.start >= block.start
                && ($0.chainID == nil || $0.chainID != block.chainID) }
            .min { $0.start < $1.start }
    }

    /// Links a block and the one after it into a routine, or adds the next
    /// block to the routine this one is in.
    func linkToNext(_ blockID: String) {
        guard let block = state.block(blockID), let next = nextBlock(after: blockID) else { return }
        if let chainID = block.chainID {
            let last = state.chain(chainID).last?.id
            state.updateBlock(next.id) { b in
                b.chainID = chainID
                b.chainName = block.chainName
            }
            if let last, last != block.id, let end = state.block(last)?.end {
                // Keep the new step at the end of the routine.
                state.updateBlock(next.id) { $0.start = end }
            }
            state.closeChain(chainID)
        } else {
            state.linkBlocks([block.id, next.id], name: "Routine")
        }
        sheet = nil
        commit()
        show("Linked “\(block.title)” and “\(next.title)”")
    }
}

extension AppModel {
    /// Plan tomorrow shows on Now whenever there's something to sort.
    var showsPlanTomorrow: Bool {
        !tomorrowCandidates.isEmpty
    }
}
