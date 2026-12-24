import SwiftUI
import DoThisNowKit

/// The Inbox and the blocks you place on the Day yourself.
extension AppModel {
    // MARK: Sources

    /// Everything the Inbox shows right now, through your filters.
    var inboxEntries: [InboxEntry] {
        engine.inbox(external: [])
    }

    /// An Inbox task, or one waiting in a day's "To place" queue.
    func inboxEntry(_ key: String) -> InboxEntry? {
        inboxEntries.first { $0.id == key } ?? queuedEntry(key)
    }

    /// The Now tab offers to connect Reminders until you answer.
    var offersReminders: Bool {
        !Screenshots.isActive && !state.inbox.reminders.on && !state.inbox.remindersOffered
    }

    /// Reads Reminders again and brings the task list in line with them.
    func refreshSources() async {
        guard !Screenshots.isActive, finishLoading() else { return }
        refreshMeetings()
        await refreshSunlight()
        let reminders = RemindersSource.shared
        guard reminders.isAuthorized else {
            reminderLists = []
            return
        }
        reminderLists = reminders.lists()
        let writes = reminderWrites
        guard let open = await reminders.fetch() else {
            sourceProblem[.reminders] = "Couldn’t read your reminders just now. I’ll try again next time you open the app."
            return
        }
        // Something was ticked off while reading, so this list is already out of date.
        if writes != reminderWrites {
            await refreshSources()
            return
        }
        sourceProblem[.reminders] = nil
        let before = state.tasks
        state.syncReminders(open, now: Date(), calendar: calendar)
        if state.tasks != before {
            if nowStep == .pick { refreshPicks() }
            commit()
        }
    }

    /// Asks for Reminders access the first time, then turns the source on.
    func connectReminders() async {
        let granted = await RemindersSource.shared.requestAccess()
        state.inbox.remindersOffered = true
        if granted {
            state.inbox.reminders.on = true
            commit()
            await refreshSources()
        } else {
            commit()
            sourceProblem[.reminders] = "Do This Now can’t see your reminders. Turn on Reminders for Do This Now in the Settings app, under Apps."
            show("Turn on Reminders for Do This Now in the Settings app, under Apps.")
        }
    }

    func declineReminders() {
        state.inbox.remindersOffered = true
        commit()
    }

    /// Sends what was finished or brought back here over to Reminders.
    func pushReminderChanges() {
        guard !Screenshots.isActive, RemindersSource.shared.isAuthorized else { return }
        for task in state.remindersToClose {
            guard let id = task.reminderID else { continue }
            reminderWrites += 1
            if RemindersSource.shared.setCompleted(true, id: id) {
                state.updateTask(task.id) { $0.reminderClosed = true }
            }
        }
        for task in state.remindersToReopen {
            guard let id = task.reminderID else { continue }
            reminderWrites += 1
            let reopened = RemindersSource.shared.setCompleted(false, id: id)
            state.updateTask(task.id) { t in
                t.reminderClosed = false
                // Deleted in Reminders: it's just a task here now.
                if !reopened { t.reminderID = nil }
            }
        }
    }

    /// Whether the Day fills the gaps between your blocks with suggestions.
    func setAutoFill(_ on: Bool) {
        state.settings.autoFill = on
        commit()
    }

    /// Names a Reminders list, such as "From my wife". An empty label removes it.
    func setListLabel(_ listID: String, _ label: String) {
        state.inbox.listLabels[listID] = label.isEmpty ? nil : label
        commit()
    }

    func setFilter(_ source: TaskSource, _ change: (inout SourceFilter) -> Void) {
        change(&state.inbox[source])
        commit()
        Task { await refreshSources() }
    }

    /// Tasks sent by Shortcuts or the Share button while the app was closed.
    func takeDroppedTasks() {
        guard !waitingForFile else { return }
        let all = InboxDropbox.take()
        guard !all.isEmpty else { return }
        let raws = all.filter { $0.raw == true }
        let notes = all.filter { $0.note == true }
        let drops = all.filter { $0.raw != true && $0.note != true }
        for raw in raws {
            state.captureRaw(raw.title, at: raw.at, via: "siri")
        }
        if let note = notes.last {
            pendingNoteText = note.notes
            sheet = .importNote(nil)
        }
        if !raws.isEmpty && drops.isEmpty {
            commit()
            show(raws.count == 1 ? "“\(raws[0].title)” saved. Finish it from Needs details." : "\(raws.count) quick adds waiting in Needs details")
            return
        }
        guard !drops.isEmpty else {
            if !raws.isEmpty { commit() }
            return
        }
        for drop in drops {
            state.inboxItems.append(InboxItem(title: drop.title, notes: drop.notes, minutes: drop.minutes, created: drop.at))
        }
        commit()
        if drops.count == 1, let drop = drops.first {
            show("“\(drop.title)” is in your Inbox")
        } else {
            show("\(drops.count) new tasks in your Inbox")
        }
    }

    // MARK: The Inbox

    func addToInbox(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        state.inboxItems.append(InboxItem(title: trimmed, created: Date()))
        commit()
    }

    /// Minutes you set yourself, or nil to go back to the estimate.
    func setMinutes(_ key: String, _ minutes: Int?) {
        if let minutes {
            state.inbox.minutes[key] = minutes
        } else {
            state.inbox.minutes.removeValue(forKey: key)
        }
        commit()
    }

    func hideFromInbox(_ key: String) {
        if !state.inbox.hidden.contains(key) { state.inbox.hidden.append(key) }
        state.removeFromQueues(key)
        sheet = nil
        commit()
        show("Hidden from the Inbox. Inbox settings can bring it back.")
    }

    func unhideAll() {
        state.inbox.hidden = []
        commit()
        Task { await refreshSources() }
        show("Everything you hid is back in the Inbox")
    }

    /// Puts an Inbox task on a day at `minute`, bumping whatever it lands on.
    func schedule(_ key: String, at minute: Int, on day: CalendarDay, minutes: Int? = nil) {
        guard let entry = inboxEntry(key) else { return }
        let block = TimeBlock(ref: entry.task.ref, title: entry.task.title, day: day, start: max(0, minute),
                              minutes: minutes ?? entry.estimate.minutes)
        state.removeFromQueues(key)
        state.blocks.append(block)
        state.blocks = reflowed(state.blocks, moving: block.id, to: block.start, day: day)
        draggingKey = nil
        sheet = nil
        dayShown = day
        commit()
        let landed = state.block(block.id)?.start ?? block.start
        // Dropped on a locked meeting: it went to the gap right after.
        let meetings = landed == block.start ? [] : engine.planDay(day).meetings
        if let meeting = meetings.first(where: { $0.end == landed }) {
            show("“\(block.title)” at \(formats.time(day, Double(landed))), after \(meeting.title)")
        } else {
            show("“\(block.title)” at \(formats.time(day, Double(landed)))")
        }
    }

    func scheduleInNextGap(_ key: String, on day: CalendarDay) {
        guard let entry = inboxEntry(key) else { return }
        if let start = openSlots(on: day, minutes: entry.estimate.minutes, limit: 1).first {
            schedule(key, at: start, on: day)
        } else {
            show("No gap that long left on this day")
        }
    }

    /// Puts several Inbox tasks on `day`, in order, each in the first gap that fits.
    func scheduleInNextGaps(_ keys: [String], on day: CalendarDay) {
        var placed = 0
        for key in keys {
            guard let entry = inboxEntry(key),
                  let start = openSlots(on: day, minutes: entry.estimate.minutes, limit: 1).first else { continue }
            state.removeFromQueues(key)
            state.blocks.append(TimeBlock(ref: entry.task.ref, title: entry.task.title, day: day, start: start,
                                          minutes: entry.estimate.minutes))
            placed += 1
        }
        guard placed > 0 else {
            show("No gap that long left on this day")
            return
        }
        dayShown = day
        dayPage = .timeline
        scrollDayToNow = true
        commit()
        let missed = keys.count - placed
        show("Put \(placed) on the day" + (missed > 0 ? ". \(missed) didn’t fit" : ""))
    }

    /// The first gaps on `day` that fit `minutes`, for the schedule sheet.
    func openSlots(on day: CalendarDay, minutes: Int, limit: Int = 4) -> [Int] {
        engine.openSlots(on: day, minutes: minutes, limit: limit)
    }

    // MARK: Blocks

    /// Moves block `id` to `minute` within `blocks` and pushes the others
    /// out of its way. Done blocks, blocks already under way and events stay
    /// put, and nothing gets pushed into the past.
    func reflowed(_ blocks: [TimeBlock], moving id: String, to minute: Int, day: CalendarDay) -> [TimeBlock] {
        let setup = reflowSetup(blocks, moving: id, day: day)
        return merge(Reflow.move(id, to: minute, in: setup.movable, obstacles: setup.obstacles, locked: setup.locked,
                                 earliest: setup.earliest), into: blocks)
    }

    private func reflowSetup(_ blocks: [TimeBlock], moving id: String, day: CalendarDay)
        -> (movable: [TimeBlock], obstacles: [TimeSpan], locked: [TimeSpan], earliest: Int) {
        let plan = engine.planDay(day)
        let n = plan.isToday ? plan.now : -1
        let onDay = blocks.filter { $0.day == day }
        let fixed = onDay.filter { $0.id != id && ($0.done || Double($0.start) < n) }
        let fixedIDs = Set(fixed.map(\.id))
        let movable = onDay.filter { !fixedIDs.contains($0.id) }
        let obstacles = plan.live.map { TimeSpan(start: $0.coreStart, end: $0.coreEnd) }
            + fixed.map { TimeSpan(start: Double($0.start), end: Double($0.end)) }
        let earliest = plan.isToday ? Int(plan.dayStart) : min(Int(plan.wake), movable.map(\.start).min() ?? Int(plan.wake))
        return (movable, obstacles, plan.locked, earliest)
    }

    private func merge(_ changed: [TimeBlock], into blocks: [TimeBlock]) -> [TimeBlock] {
        let byID = Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0) })
        return blocks.map { byID[$0.id] ?? $0 }
    }

    /// Dragging a block: everything it bumps moves live, and springs back
    /// if you drag away again.
    func dragBlock(_ id: String, by points: CGFloat, pointsPerMinute: CGFloat) {
        if blockDrag?.id != id {
            guard let block = state.block(id) else { return }
            let setup = reflowSetup(state.blocks, moving: id, day: block.day)
            blockDrag = BlockDrag(id: id, original: state.blocks, movable: setup.movable, start: block.start,
                                  obstacles: setup.obstacles, locked: setup.locked, earliest: setup.earliest, target: block.start,
                                  push: engine.planDay(block.day).push)
            draggingBlockID = id
        }
        guard var drag = blockDrag else { return }
        let target = max(0, Reflow.snap(Double(drag.start) + Double(points / pointsPerMinute)))
        guard target != drag.target else { return }
        drag.target = target
        blockDrag = drag
        state.blocks = merge(Reflow.move(id, to: target, in: drag.movable, obstacles: drag.obstacles, locked: drag.locked,
                                         earliest: drag.earliest),
                             into: drag.original)
    }

    /// Where the finger is during a block drag, in screen points.
    func trackBlockDrag(at point: CGPoint) {
        let over = sideListFrame?.contains(point) ?? false
        if over != blockOverSideList { blockOverSideList = over }
    }

    func endBlockDrag() {
        guard let drag = blockDrag else { return }
        blockDrag = nil
        draggingBlockID = nil
        if blockOverSideList {
            blockOverSideList = false
            state.blocks = drag.original
            unschedule(drag.id)
            return
        }
        followChain(drag.id)
        commit()
        if let day = state.block(drag.id)?.day {
            let push = engine.planDay(day).push
            if push > drag.push + 4 && state.settings.sound { Sounds.groan(push: push) }
        }
    }

    /// VoiceOver's swipe up and down on a block, five minutes at a time.
    func nudgeBlock(_ id: String, by minutes: Int) {
        guard let block = state.block(id) else { return }
        moveBlock(id, to: block.start + minutes)
    }

    func moveBlock(_ id: String, to minute: Int) {
        guard let block = state.block(id) else { return }
        state.blocks = reflowed(state.blocks, moving: id, to: max(0, minute), day: block.day)
        followChain(id)
        commit()
    }

    func setBlockMinutes(_ id: String, _ minutes: Int) {
        guard let block = state.block(id) else { return }
        state.updateBlock(id) { $0.minutes = max(1, minutes) }
        state.blocks = reflowed(state.blocks, moving: id, to: block.start, day: block.day)
        if let chainID = block.chainID { state.closeChain(chainID) }
        commit()
    }

    /// Back to the Inbox: off the day, still to do.
    func unschedule(_ id: String) {
        let title = state.block(id)?.title ?? ""
        let someday = state.block(id).flatMap { $0.ref.source == .inbox ? somedayID($0.ref.id) : nil } != nil
        state.blocks.removeAll { $0.id == id }
        sheet = nil
        commit()
        show(someday ? "“\(title)” is back on your Someday list" : "“\(title)” is back in the Inbox")
    }

    func startBlock(_ id: String) {
        guard let block = state.block(id) else { return }
        let task = block.ref.source == .app ? state.task(block.ref.id) : nil
        startSession(tasks: task.map { [$0] } ?? [], title: block.title, minutes: block.minutes)
        state.active?.blockID = block.id
        state.active?.ref = task == nil ? block.ref : nil
        commit()
    }

    /// Ticks off a block and the task behind it, wherever it lives.
    func completeBlock(_ id: String) {
        guard let block = state.block(id) else { return }
        state.updateBlock(id) { $0.done = true }
        sheet = nil
        completeSource(block.ref, minutes: block.minutes)
        commit()
        show("Done: “\(block.title)”")
    }

    /// Ticks off an Inbox task without putting it on a day.
    func completeEntry(_ key: String) {
        guard let entry = inboxEntry(key) else { return }
        sheet = nil
        completeSource(entry.task.ref, minutes: entry.estimate.minutes)
        commit()
        show("Done: “\(entry.task.title)”")
    }

    /// Marks a task done in the place it came from. Tasks that mirror a
    /// reminder tick it off through `pushReminderChanges`.
    private func completeSource(_ ref: SourceRef, minutes: Int) {
        let now = Date()
        switch ref.source {
        case .app:
            guard let task = state.task(ref.id) else { return }
            if task.kind == .recurring {
                state.log.append(LogEntry(taskID: task.id, at: now, minutes: minutes))
                state.updateTask(task.id) { $0.lastDone = now }
            } else {
                state.updateTask(task.id) { t in
                    t.done = true
                    t.doneAt = now
                    t.lastDone = now
                }
                state.finishBlocks(for: ref)
            }
        case .inbox:
            if completeSomedayBlock(ref, minutes: minutes) { return }
            if let index = state.inboxItems.firstIndex(where: { $0.id == ref.id }) {
                state.inboxItems[index].done = true
                state.inboxItems[index].doneAt = now
            }
            state.finishBlocks(for: ref)
        case .reminders:
            // A block placed before reminders became tasks.
            RemindersSource.shared.setCompleted(true, id: ref.id)
            state.finishBlocks(for: ref)
        case .google:
            // Google Tasks is gone, but a saved block can still point at it.
            state.finishBlocks(for: ref)
        }
    }

    func reopenBlock(_ id: String) {
        state.updateBlock(id) { $0.done = false }
        commit()
    }
}
