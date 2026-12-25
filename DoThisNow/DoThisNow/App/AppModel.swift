import SwiftUI
import UIKit
import Observation
import DoThisNowKit

/// App state: the saved planner, what's on screen, and every action the
/// web app's buttons performed.
@Observable
@MainActor
final class AppModel {
    /// One model for the whole app, so widget and Lock Screen buttons can
    /// reach it even when iOS runs them with no window open.
    static let shared = AppModel()

    enum Tab: String { case now, tasks, day, track, wake }
    enum NowStep { case ask, pick }
    enum PickPanel { case done, later }
    /// The Day tab shows the timeline, the Inbox page or Trip mode.
    enum DayPage: String { case timeline, inbox, trip }

    enum Sheet: Identifiable {
        case newTask
        case editTask(String)
        case newEvent(CalendarDay)
        case editEvent(String)
        case settings
        case dayItem(String)
        case meal
        /// An Inbox task, by source key: when and how long.
        case schedule(String)
        case block(String)
        case inboxSettings
        case activity(String)
        case newActivity
        case timing(String)
        /// A run you forgot to time, for an activity.
        case newTiming(String)
        /// A step in the morning routine; nil adds one.
        case routineStep(String?)
        case sleep
        case alarm
        /// Catching up on what you missed earlier today.
        case replan
        /// Picking a day, with no time, for a task (by source key).
        case sendToDay(String)
        /// Places and the rules that start and stop Track timers by them.
        case places
        /// What fits in the free time between two meetings.
        case useGap(MeetingGap)
        /// A new Someday idea, optionally in a category.
        case newSomeday(String?)
        case editSomeday(String)
        case somedayCategories
        case somedayCheckIn
        /// The places and things to do list.
        case outings
        /// One text box: save a raw task in a few seconds.
        case quickCapture
        /// Going through "Needs details" one at a time.
        case finishRaw
        /// Pasting a note; the id of an earlier paste to update, or nil.
        case importNote(String?)
        /// The bedtime planning game.
        case planTomorrow
        /// Background stages and routines for a day.
        case stages(CalendarDay)
        case editStage(String?, CalendarDay)
        case editRoutine(String?)
        /// Picking what goes on the web page she replies on.
        case sharePlan

        var id: String {
            switch self {
            case .newTask: return "new-task"
            case .editTask(let id): return "task-" + id
            case .newEvent(let day): return "new-event-" + day.key
            case .editEvent(let id): return "event-" + id
            case .settings: return "settings"
            case .dayItem(let id): return "item-" + id
            case .meal: return "meal"
            case .schedule(let key): return "schedule-" + key
            case .block(let id): return "block-" + id
            case .inboxSettings: return "inbox-settings"
            case .activity(let id): return "activity-" + id
            case .newActivity: return "new-activity"
            case .timing(let id): return "timing-" + id
            case .newTiming(let id): return "new-timing-" + id
            case .routineStep(let id): return "routine-" + (id ?? "new")
            case .sleep: return "sleep"
            case .alarm: return "alarm"
            case .replan: return "replan"
            case .sendToDay(let key): return "send-to-day-" + key
            case .places: return "places"
            case .useGap(let gap): return "gap-" + gap.id
            case .newSomeday(let category): return "new-someday-" + (category ?? "")
            case .editSomeday(let id): return "someday-" + id
            case .somedayCategories: return "someday-categories"
            case .somedayCheckIn: return "someday-check-in"
            case .outings: return "outings"
            case .quickCapture: return "quick-capture"
            case .finishRaw: return "finish-raw"
            case .importNote(let id): return "import-note-" + (id ?? "new")
            case .planTomorrow: return "plan-tomorrow"
            case .stages(let day): return "stages-" + day.key
            case .editStage(let id, let day): return "stage-" + (id ?? "new") + day.key
            case .editRoutine(let id): return "routine-edit-" + (id ?? "new")
            case .sharePlan: return "share-plan"
            }
        }
    }

    /// The full-screen camera: to turn the alarm off, or to save a new code.
    enum ScanMode: String, Identifiable {
        case stopAlarm, addCode

        var id: String { rawValue }
    }

    /// A list in Reminders.
    struct SourceList: Identifiable, Hashable {
        let id: String
        let name: String
    }

    /// A block being dragged: where everything was when the drag began.
    struct BlockDrag {
        let id: String
        let original: [TimeBlock]
        /// The blocks on that day that can be pushed.
        let movable: [TimeBlock]
        let start: Int
        let obstacles: [TimeSpan]
        /// Locked meetings: the dragged block can't land on them.
        let locked: [TimeSpan]
        let earliest: Int
        var target: Int
        let push: Double
    }

    /// What Replan changed, so one tap puts it back.
    struct ReplanUndo {
        let blocks: [TimeBlock]
        let tasks: [TaskItem]
        let hidden: [String]
        let count: Int
    }

    enum SideListMode: String { case inbox, tasks }

    /// What happened when the saved file wouldn't open.
    enum LoadProblem: String {
        /// The backup was used.
        case restored
        /// There was no usable backup, so the app started empty.
        case damaged

        var message: String {
            switch self {
            case .restored:
                return "Your saved tasks wouldn’t open, so this is the backup copy. Your last few changes may be missing. The file that wouldn’t open is kept on this iPhone."
            case .damaged:
                return "Your saved tasks wouldn’t open, and there was no backup to use, so the app started empty. The file is kept on this iPhone. Don’t delete the app, because that erases it. Tasks from Reminders come back once Reminders is connected again."
            }
        }
    }

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let message: String
    }

    /// Changed only through the actions here and in the AppModel extensions.
    var state: PlannerState
    /// Moves forward once a minute, so plans and labels stay current.
    private(set) var now: Date
    var tab: Tab {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: Keys.tab) }
    }
    var nowStep: NowStep = .ask
    private(set) var picks: [Candidate] = []
    private(set) var pickIndex = 0
    var panel: PickPanel?
    private(set) var available = 60
    var dayShown: CalendarDay
    var moodOpen = false
    var sheet: Sheet?
    private(set) var toast: Toast?
    /// The event moved most recently wins clashes.
    private(set) var lastMovedEventID: String?
    /// Set when the Day tab opens, so the timeline scrolls to now.
    var scrollDayToNow = false
    var scanMode: ScanMode?

    /// Your lists in Reminders, for the task source filters.
    var reminderLists: [SourceList] = []
    /// Your calendars, for picking which ones bring in locked meetings.
    var meetingCalendars: [SourceList] = []
    /// Why meetings couldn't be read, for Settings.
    var meetingsProblem: String?
    /// Counts changes sent to Reminders, so a read that overlapped one starts over.
    @ObservationIgnored var reminderWrites = 0
    /// Why a source couldn't be read, for the Inbox settings.
    var sourceProblem: [TaskSource: String] = [:]
    var inboxOpen = false
    var dayPage: DayPage = .timeline
    /// The Day tab shows the whole week (Monday to Sunday) instead of one day.
    var weekShown = false
    /// Which side the next day slides in from after a swipe or an arrow.
    var daySlideEdge: Edge = .trailing
    /// The Day timeline fills the screen. Remembered, so the Day tab opens the way you left it.
    var dayFullScreen: Bool {
        didSet { UserDefaults.standard.set(dayFullScreen, forKey: Keys.dayFullScreen) }
    }
    /// The Inbox task being dragged onto the timeline.
    var draggingKey: String?
    var draggingBlockID: String?
    /// The suggestion being dragged on the timeline (`chunk id#part`), drawn on top.
    var draggingSuggestion: String?
    @ObservationIgnored var blockDrag: BlockDrag?
    /// On iPad, a block dragged over the left column goes back to the Inbox when let go.
    var blockOverSideList = false
    @ObservationIgnored var sideListFrame: CGRect?
    /// The day as it was before the last Replan, for Undo.
    var replanUndo: ReplanUndo?
    /// The left column on iPad shows every source, or only Do This Now's tasks.
    var sideList: SideListMode = .inbox
    /// A note sent by the "Import a note" shortcut, for the import preview.
    var pendingNoteText: String?

    let formats: Formats
    @ObservationIgnored private var skip: Set<String> = []
    @ObservationIgnored private var drag: (id: String, startArrive: Double, push: Double)?
    @ObservationIgnored private var saveFile: SaveFile<PlannerState>
    /// The saved file is there but can't be read yet (the iPhone restarted and
    /// hasn't been unlocked). Nothing is saved, rung or cleared until it is.
    @ObservationIgnored private(set) var waitingForFile = false
    /// Set when the saved file wouldn't open, until you've seen the message.
    private(set) var loadProblem: LoadProblem? {
        didSet { UserDefaults.standard.set(loadProblem?.rawValue, forKey: Keys.loadProblem) }
    }

    private enum Keys {
        static let tab = "tab"
        static let dayFullScreen = "dayFullScreen"
        static let loadProblem = "loadProblem"
    }

    init() {
        let calendar = Calendar.autoupdatingCurrent
        formats = Formats(calendar: calendar)
        let now = Date()
        self.now = now
        dayShown = CalendarDay(now, calendar: calendar)
        tab = Tab(rawValue: UserDefaults.standard.string(forKey: Keys.tab) ?? "") ?? .now
        dayFullScreen = !Screenshots.isActive && UserDefaults.standard.bool(forKey: Keys.dayFullScreen)

        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        saveFile = SaveFile(url: folder.appendingPathComponent(Screenshots.isActive ? "screenshots.json" : "planner.json"))
        if Screenshots.isActive {
            var sample = PlannerState()
            sample.loadExamples(now: now, calendar: calendar)
            sample.context.timeMinutes = 60
            state = sample
            _ = saveFile.load(giveUp: true)
            loadSomedayExample()
            openScreenshotScreen()
        } else {
            state = PlannerState()
            loadProblem = UserDefaults.standard.string(forKey: Keys.loadProblem).flatMap { LoadProblem(rawValue: $0) }
            load(giveUp: false)
        }
        if !waitingForFile { afterLoading() }
    }

    /// Reads the saved file. One that won't open is kept aside, never saved over.
    private func load(giveUp: Bool) {
        waitingForFile = false
        switch saveFile.load(giveUp: giveUp) {
        case .empty:
            break
        case .loaded(let saved):
            state = saved
        case .restored(let saved):
            state = saved
            loadProblem = .restored
        case .damaged:
            // Someone who used the app before keeps every tab.
            state.settings.showTrack = true
            state.settings.showWake = true
            loadProblem = .damaged
        case .unavailable:
            waitingForFile = true
        }
    }

    private func afterLoading() {
        if state.settings.sunCheckIn && !Screenshots.isActive {
            state.ensureOutsideActivity()
        }
        leaveHiddenTab()
        takeDroppedTasks()
        takeTimerCommands()
        syncTimers()
    }

    /// Reads the saved file again if it couldn't be read at launch. Returns
    /// whether the saved tasks are in. Call only once the app has launched.
    @discardableResult
    func finishLoading() -> Bool {
        guard waitingForFile else { return true }
        load(giveUp: UIApplication.shared.isProtectedDataAvailable)
        guard !waitingForFile else { return false }
        afterLoading()
        // Replays any place crossings that arrived in the meantime.
        PlaceWatcher.shared.attach(self)
        return true
    }

    func dismissLoadProblem() {
        loadProblem = nil
    }

    /// Goes to the screen named by `-screenshots`: now, pick, doing, tasks, day,
    /// dayfull, week, inbox, inboxpage, replan, trip, tripcatchup, triprank, track, places or wake.
    private func openScreenshotScreen() {
        switch Screenshots.screen {
        case "pick":
            tab = .now
            go()
        case "doing":
            tab = .now
            go()
            startCurrentPick()
        case "tasks":
            tab = .tasks
        case "someday":
            tab = .tasks
        case "somedaypick":
            tab = .now
            go()
            if let index = picks.firstIndex(where: { somedayID(of: $0) != nil }) { pickIndex = index }
        case "somedayadd":
            tab = .now
            sheet = .newSomeday(nil)
        case "outings":
            tab = .now
            loadOutingExample()
            sheet = .outings
        case "headsup":
            tab = .now
            loadOutingExample()
            state.context.company = .boys
            let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
            if let task = state.activeTasks.first {
                state.setHeadsUp(HeadsUp(ref: .task, refID: task.id, title: task.title, day: today,
                                         start: min(1439, minute + 14)), for: .task, task.id)
            }
        case "somedaycheckin":
            tab = .tasks
            sheet = .somedayCheckIn
        case "day":
            tab = .day
            openDayTab()
        case "dayfull":
            tab = .day
            openDayTab()
            dayFullScreen = true
        case "week":
            tab = .day
            openDayTab()
            weekShown = true
            // One task waiting on tomorrow, so the count shows.
            if let entry = inboxEntries.first {
                state.sendToDay(entry.task.ref, today.adding(days: 1, calendar: calendar), today: today)
            }
        case "inbox":
            tab = .day
            openDayTab()
            inboxOpen = true
        case "inboxpage":
            tab = .day
            openDayTab()
            dayPage = .inbox
        case "replan":
            tab = .day
            openDayTab()
            let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
            state.blocks.append(TimeBlock(ref: SourceRef(.inbox, "replan-example"), title: "Call the plumber", day: today,
                                          start: max(0, minute - 120), minutes: 30))
            sheet = .replan
        case "trip", "tripcatchup", "triprank":
            tab = .day
            openDayTab()
            dayPage = .trip
        case "track":
            state.settings.showTrack = true
            tab = .track
            state.running = RunningTimer(activityID: state.activities.first?.id, title: state.activities.first?.name ?? "Shower",
                                         startedAt: now.addingTimeInterval(-7 * 60 - 12))
            state.breaks.day = today
            state.breaks.seconds = 18 * 60
        case "places":
            state.settings.showTrack = true
            tab = .track
            loadPlaceExample()
            sheet = .places
        case "gap":
            tab = .now
            loadGapExample()
            if let gap = state.meetingGaps(on: today).first { sheet = .useGap(gap) }
        case "plantomorrow":
            tab = .now
            sheet = .planTomorrow
        case "shareplan":
            tab = .day
            openDayTab()
            for (index, task) in state.activeTasks.filter({ $0.kind == .task }).prefix(3).enumerated() {
                state.blocks.append(TimeBlock(ref: SourceRef(.app, task.id), title: task.title, day: today,
                                              start: 14 * 60 + index * 60, minutes: 45))
            }
            sheet = .sharePlan
        case "replies":
            tab = .now
            loadReplyExample()
        case "capture":
            tab = .now
            state.captureRaw("do the dishes", at: now)
            state.captureRaw("call about the car", at: now)
            sheet = .finishRaw
        case "noteimport":
            tab = .tasks
            pendingNoteText = "Groceries:\n- Milk\n- Eggs\n☐ Call the dentist\n1. Pay the water bill"
            sheet = .importNote(nil)
        case "stages":
            tab = .day
            openDayTab()
            let next = today.adding(days: 1, calendar: calendar)
            dayShown = next
            state.saveStage(Stage(kind: .travel, name: "Pick up the kids", day: next, start: 15 * 60, end: 15 * 60 + 45))
            let routine = Routine(name: "Morning routine", steps: [ChainStep(title: "Get ready", minutes: 20),
                                                                   ChainStep(title: "Breakfast", minutes: 15),
                                                                   ChainStep(title: "Walk", minutes: 25)])
            state.saveRoutine(routine)
            state.placeRoutine(routine.id, on: next, at: state.settings.wake)
            state.blocks.append(TimeBlock(ref: SourceRef(.inbox, "stage-example"), title: "Movie night", day: next,
                                          start: state.settings.bed - 60, minutes: 120))
        case "wake":
            state.settings.showWake = true
            tab = .wake
            state.wake.alarm.on = true
            state.wake.alarm.codes = [WakeCode(name: "Toothpaste", payload: "screenshot")]
        default:
            tab = .now
        }
    }

    var calendar: Calendar { formats.calendar }

    var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    /// How hot a task is, or nil when Task heat colors is off.
    func heat(_ task: TaskItem) -> TaskHeat? {
        guard state.settings.taskHeat else { return nil }
        return task.heat(today: today, calendar: calendar)
    }

    /// Heat for an Inbox row or a block: its app task's heat when it has
    /// one (so snoozes count), else the source's own due date and priority.
    func heat(for ref: SourceRef, source: SourceTask? = nil) -> TaskHeat? {
        guard state.settings.taskHeat else { return nil }
        if let task = state.task(for: ref) { return task.heat(today: today, calendar: calendar) }
        return source?.heat(today: today, calendar: calendar)
    }

    var engine: Engine {
        Engine(state: state, now: now, formats: formats, preferredEventID: lastMovedEventID)
    }

    var currentPick: Candidate? {
        picks.indices.contains(pickIndex) ? picks[pickIndex] : nil
    }

    var morePicks: Int {
        max(0, picks.count - pickIndex - 1)
    }

    // MARK: Saving

    func commit() {
        guard finishLoading() else { return }
        pushReminderChanges()
        state.updatedAt = Date()
        state.prune(now: Date(), calendar: calendar)
        do {
            try saveFile.save(state)
        } catch {
            show("Couldn’t save just now. Your change will be saved with the next one.")
        }
        Notifier.sync(state, now: Date())
        syncAlarms()
        syncTimers()
    }

    func show(_ message: String) {
        toast = Toast(message: message)
    }

    func clearToast(_ id: UUID) {
        if toast?.id == id { toast = nil }
    }

    // MARK: Clock

    /// Called every second while the app is open.
    func tick(_ date: Date = Date()) {
        guard finishLoading() else { return }
        if Int(date.timeIntervalSince1970 / 60) != Int(now.timeIntervalSince1970 / 60) {
            now = date
            if dayShown < today { dayShown = today }
            dropHiddenPicks()
            // Starts or ends a heads-up countdown on the Lock Screen.
            syncTimers()
        }
        if var session = state.active, !session.chimed, session.pausedAt == nil, session.isOver(at: date) {
            session.chimed = true
            state.active = session
            if state.settings.sound { Sounds.chime() }
            commit()
        }
        checkBreak(date)
        checkAlarm()
        takeTimerCommands()
    }

    func refreshNow() {
        now = Date()
    }

    // MARK: Now: asking

    func setContext(_ change: (inout NowContext) -> Void) {
        change(&state.context)
        commit()
    }

    /// "Tell me what to do"
    func go() {
        refreshNow()
        available = engine.availableMinutes(state.context)
        skip = []
        refreshPicks()
        nowStep = .pick
    }

    func back() {
        nowStep = .ask
        panel = nil
    }

    func refreshPicks() {
        picks = engine.recommendWithExtras(state.context, available: available, skip: skip)
        pickIndex = 0
        panel = nil
    }

    /// Takes picks off the "Do this." card once their tasks stop showing,
    /// such as a work task when work hours end (see `AppModel+WorkLife`).
    func dropHiddenPicks() {
        guard !picks.isEmpty else { return }
        let shown = Set(visible.activeTasks.map(\.id))
        let current = currentPick?.id
        let kept = picks.filter { pick in pick.tasks.allSatisfy { shown.contains($0.id) } }
        guard kept.count != picks.count else { return }
        picks = kept
        pickIndex = kept.firstIndex { $0.id == current } ?? 0
        panel = nil
    }

    func togglePanel(_ value: PickPanel) {
        panel = panel == value ? nil : value
    }

    // MARK: Now: the pick

    func startCurrentPick() {
        guard let pick = currentPick else { return }
        if somedayID(of: pick) != nil {
            startSomedayPick(pick)
            return
        }
        if outingID(of: pick) != nil {
            startOutingPick(pick)
            return
        }
        startSession(tasks: pick.tasks, title: pick.title, minutes: pick.minutes)
    }

    func startSession(tasks: [TaskItem], title: String, minutes: Int) {
        state.startSession(tasks: tasks, title: title, minutes: minutes, at: Date())
        tab = .now
        nowStep = .ask
        panel = nil
        sheet = nil
        Notifier.requestPermission()
        if state.settings.timerAlerts { TimerAlertCenter.authorize() }
        commit()
    }

    func markDone(_ when: DoneWhen) {
        guard let pick = currentPick else { return }
        if let id = somedayID(of: pick) {
            markSomedayDone(pick, id: id)
            return
        }
        if let id = outingID(of: pick) {
            markOutingDone(pick, id: id)
            return
        }
        state.markAlreadyDone(pick, when: when, now: Date())
        refreshPicks()
        commit()
        show(pick.tasks.count > 1 ? "Nice. All crossed off." : "Nice. “\(pick.title)” is crossed off.")
    }

    func snooze(_ choice: SnoozeChoice) {
        guard let pick = currentPick else { return }
        let date = choice.date(from: Date(), wake: state.settings.wake, calendar: calendar)
        if let id = somedayID(of: pick) {
            snoozeSomeday(id, until: date)
            return
        }
        if let id = outingID(of: pick) {
            snoozeOuting(id, until: date)
            return
        }
        state.snooze(pick.tasks.map(\.id), until: date)
        refreshPicks()
        Notifier.requestPermission()
        commit()
        show("I’ll bring it back \(formats.when(date, now: Date()))")
    }

    /// "Just show me something else"
    func skipPick() {
        guard let pick = currentPick else { return }
        skip.formUnion(pick.tasks.map(\.id))
        skip.insert(pick.id)
        refreshPicks()
    }

    /// Jumps straight to one task, from a check-in or a reminder.
    func forcePick(_ id: String) {
        guard let task = state.task(id) else { return }
        refreshNow()
        let e = engine
        available = e.availableMinutes(state.context)
        skip = []
        let block = task.minBlock > 0 ? task.minBlock : 15
        let first = e.candidate(for: task, context: nil, available: max(available, block), position: e.tierPositions()[id])
            ?? Candidate(kind: .task, id: id, tasks: [task], title: task.title, minutes: min(e.remaining(task), 30),
                         score: 0, reasons: [], finish: false)
        picks = [first] + e.recommend(state.context, available: available, skip: [id])
        pickIndex = 0
        panel = nil
        nowStep = .pick
        tab = .now
        state.quietNudge(id, days: 7, now: Date())
        commit()
    }

    // MARK: Now: doing

    func pause() {
        state.pauseSession(at: Date())
        commit()
    }

    func resume() {
        state.resumeSession(at: Date())
        commit()
    }

    func extend() {
        state.extendSession()
        commit()
    }

    func endSession(finished: Bool) {
        earnBreakForSession(at: Date())
        logSomedaySession(finished: finished, at: Date())
        logOutingSession(finished: finished, at: Date())
        let message = state.endSession(finished: finished, at: Date())
        nowStep = .ask
        commit()
        if let message { show(message) }
    }

    func cancelSession() {
        state.active = nil
        commit()
        show("Cancelled. Nothing logged.")
    }

    func tick(taskID: String, checked: Bool) {
        state.tick(taskID: taskID, checked: checked, at: Date())
        commit()
    }

    // MARK: Banners and check-ins

    func remindGo(_ id: String) {
        state.clearReminder(id)
        forcePick(id)
    }

    func remindDismiss(_ id: String) {
        state.clearReminder(id)
        commit()
    }

    func cafeDismiss() {
        state.cafeDismissed = today
        commit()
    }

    func cafeGo() {
        state.context.place = .computer
        state.cafeDismissed = today
        commit()
        go()
    }

    func nudgeSerious(_ id: String) {
        if let tier = state.nudgeSerious(id, now: Date()) { show("Moved up to \(Tier.name(tier))") }
        commit()
    }

    func nudgeLower(_ id: String) {
        if let tier = state.nudgeLower(id, now: Date()) { show("Moved down to \(Tier.name(tier))") }
        commit()
    }

    func letGo(_ id: String) {
        let title = state.task(id)?.title ?? ""
        state.letGo(id, now: Date())
        state.blocks.removeAll { $0.ref == SourceRef(.app, id) && !$0.done }
        commit()
        show("Let go of “\(title)”")
    }

    func loosen(_ id: String, to weekly: Int) {
        state.loosenGoal(id, to: weekly, now: Date())
        commit()
        show("Goal is now \(TimeText.duration(weekly)) a week")
    }

    func keepGoal(_ id: String) {
        state.quietNudge(id, days: 21, now: Date())
        commit()
        show("Keeping it. I’ll check back in 3 weeks.")
    }

    func remindNextWeek(_ id: String) {
        state.quietNudge(id, days: 7, now: Date())
        commit()
    }

    // MARK: Tasks

    func save(_ task: TaskItem) {
        let isNew = state.task(task.id) == nil
        if isNew {
            state.tasks.append(task)
        } else {
            let before = state.task(task.id)?.deadline
            state.updateTask(task.id) { saved in
                saved = task
                saved.coolIfDeadlineMovedLater(from: before)
            }
        }
        if let reminderID = task.reminderID {
            reminderWrites += 1
            RemindersSource.shared.update(reminderID, title: task.title, notes: task.notes, deadline: task.deadline, calendar: calendar)
        }
        sheet = nil
        if nowStep == .pick { refreshPicks() }
        commit()
        show(isNew ? "Added “\(task.title)”" : "Saved")
    }

    func deleteTask(_ id: String) {
        let fromReminders = state.task(id)?.reminderID != nil
        state.deleteTask(id)
        sheet = nil
        if nowStep == .pick { refreshPicks() }
        commit()
        show(fromReminders ? "Removed here. It’s still in Reminders." : "Deleted")
    }

    /// Swipe to cross off a one-time task from the list.
    func markTaskDone(_ id: String) {
        let date = Date()
        state.updateTask(id) { task in
            task.done = true
            task.doneAt = date
            task.lastDone = date
        }
        state.finishBlocks(for: SourceRef(.app, id))
        commit()
        show("Done: “\(state.task(id)?.title ?? "")”")
    }

    func moveTask(_ id: String, toTier tier: Int) {
        state.updateTask(id) { $0.tier = tier }
        commit()
    }

    func restore(_ id: String) {
        state.restore(id, now: Date())
        commit()
    }

    func applyOrder(_ rows: [(id: String, tier: Int)]) {
        state.applyOrder(rows)
        commit()
    }

    func loadExamples() {
        state.loadExamples(now: Date(), calendar: calendar)
        sheet = nil
        commit()
        show("Loaded example tasks")
    }

    func removeExamples() {
        state.removeExamples()
        nowStep = .ask
        sheet = nil
        commit()
        show("Examples removed")
    }

    func eraseEverything() {
        state.eraseEverything()
        saveFile.deleteCopies()
        nowStep = .ask
        sheet = nil
        commit()
        show("Everything erased")
    }

    /// Goes to the Track tab, bringing it back if it's switched off.
    func openTrack() {
        if !state.settings.showTrack {
            state.settings.showTrack = true
            commit()
        }
        tab = .track
    }

    /// Back to Now when the tab you're on is switched off in Settings.
    private func leaveHiddenTab() {
        if (tab == .track && !state.settings.showTrack) || (tab == .wake && !state.settings.showWake) {
            tab = .now
        }
    }

    func saveSettings(_ settings: PlannerSettings) {
        state.settings = settings
        leaveHiddenTab()
        sheet = nil
        commit()
        show("Settings saved")
    }

    // MARK: Day

    /// How far ahead the Day tab goes: today plus 13 days.
    static let daysAhead = 13

    func showDay(offset: Int) {
        let target = dayShown.adding(days: offset, calendar: calendar)
        let distance = today.days(until: target, calendar: calendar)
        guard (0...Self.daysAhead).contains(distance) else { return }
        daySlideEdge = offset < 0 ? .leading : .trailing
        dayShown = target
    }

    /// True while a block, an event's arrival or an Inbox task is being
    /// dragged on the Day, so a sideways swipe doesn't change the day under it.
    var isDraggingOnDay: Bool {
        drag != nil || draggingBlockID != nil || draggingKey != nil
    }

    func openDayTab() {
        refreshNow()
        dayShown = today
        // Trip mode stays open while you're out, so it's one tap away.
        if dayPage != .trip { dayPage = .timeline }
        scrollDayToNow = true
    }

    func setDayFullScreen(_ on: Bool) {
        dayFullScreen = on
        dayPage = .timeline
        scrollDayToNow = true
    }

    func save(_ event: PlannerEvent) {
        let isNew = !state.events.contains { $0.id == event.id }
        if isNew {
            state.events.append(event)
        } else if let index = state.events.firstIndex(where: { $0.id == event.id }) {
            state.events[index] = event
        }
        lastMovedEventID = event.id
        sheet = nil
        commit()
        show(isNew ? "Added “\(event.title)”" : "Saved")
    }

    func deleteEvent(_ id: String) {
        state.deleteEvent(id)
        sheet = nil
        commit()
        show("Event deleted")
    }

    func setDinner(_ mode: DinnerMode) {
        state.updateDay(dayShown) { $0.dinner = mode }
        sheet = nil
        commit()
        show("Dinner: \(mode.label.lowercased())")
    }

    /// The chunk (and its pieces) behind a block on the Day view.
    func chunk(_ id: String, in plan: DayPlan) -> Chunk? {
        plan.items.first { $0.chunk.id == id }?.chunk ?? plan.ghosts.first { $0.chunk.id == id }?.chunk
    }

    func startFromDay(_ id: String) {
        guard let chunk = chunk(id, in: engine.planDay(dayShown)) else { return }
        startSession(tasks: chunk.tasks, title: chunk.title, minutes: Int(chunk.minutes.rounded()))
    }

    func toggleMust(_ id: String) {
        let before = engine.planDay(dayShown)
        guard let chunk = chunk(id, in: before) else { return }
        let ids = chunk.tasks.map(\.id)
        state.updateDay(dayShown) { config in
            var must = Set(config.must)
            let on = ids.contains { must.contains($0) }
            for taskID in ids {
                if on { must.remove(taskID) } else { must.insert(taskID) }
            }
            config.must = Array(must)
        }
        sheet = nil
        commit()
        let after = engine.planDay(dayShown).push
        if after > before.push + 4 && state.settings.sound { Sounds.groan(push: after) }
    }

    func skipForDay(_ id: String) {
        guard let chunk = chunk(id, in: engine.planDay(dayShown)) else { return }
        let ids = Set(chunk.tasks.map(\.id))
        state.updateDay(dayShown) { config in
            config.skip = Array(Set(config.skip).union(ids))
            config.must.removeAll { ids.contains($0) }
        }
        sheet = nil
        commit()
        show("Taken off this day")
    }

    func unskip(_ taskID: String) {
        state.updateDay(dayShown) { $0.skip.removeAll { $0 == taskID } }
        commit()
    }

    /// Dragging an event's solid core sets when you arrive.
    func dragArrival(of event: PlannedEvent, by points: CGFloat, pointsPerMinute: CGFloat) {
        if drag?.id != event.id {
            drag = (event.id, event.arrive, engine.planDay(dayShown).push)
        }
        guard let drag else { return }
        let low = event.winStart, high = event.winEnd - event.stay
        let raw = drag.startArrive + Double(points / pointsPerMinute)
        let minute = max(low, min(high, (raw / 5).rounded() * 5))
        setArrival(event.id, minute: minute, windowStart: low)
    }

    func endArrivalDrag() {
        guard let drag else { return }
        self.drag = nil
        commit()
        let push = engine.planDay(dayShown).push
        if push > drag.push + 4 && state.settings.sound { Sounds.groan(push: push) }
    }

    /// VoiceOver's swipe up and down on an event, five minutes at a time.
    func nudgeArrival(of event: PlannedEvent, by minutes: Double) {
        let low = event.winStart, high = event.winEnd - event.stay
        setArrival(event.id, minute: max(low, min(high, event.arrive + minutes)), windowStart: low)
        commit()
    }

    private func setArrival(_ id: String, minute: Double, windowStart: Double) {
        guard let index = state.events.firstIndex(where: { $0.id == id }) else { return }
        let value: Int? = minute <= windowStart ? nil : Int(minute.rounded())
        if state.events[index].arrive != value { state.events[index].arrive = value }
        lastMovedEventID = id
    }
}
