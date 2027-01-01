import SwiftUI
import Observation
import UserNotifications
import OMMKit

/// App state: saved progress, the home grid's picks, the workout in progress
/// and any stretch routine.
@Observable
@MainActor
final class AppModel {
    enum Screen: Equatable {
        case home
        case workout
        case cardio
        case stretch
        case complete(days: Int)
    }

    /// The preset editor sheet: a new preset, or a saved one to change.
    enum PresetSheet: Identifiable {
        case new
        case edit(Preset)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let preset): return preset.id.uuidString
            }
        }
    }

    /// The stretch routine editor sheet: a new routine (maybe filled in from
    /// "For you today"), or a saved one to change.
    enum RoutineSheet: Identifiable {
        case new(StretchRoutine)
        case edit(StretchRoutine)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let routine): return routine.id.uuidString
            }
        }
    }

    /// The Stretch tab's automatic routine and why it picked what it did.
    struct TodayStretch {
        /// Trained today or yesterday.
        let sore: [MuscleGroup]
        /// Likely next in the program; included when the switch is on or nothing is sore.
        let upcoming: [MuscleGroup]
        let steps: [StretchStep]
    }

    /// The bar on the home screen after a one-tap log, with Undo.
    struct QuickLogNote: Equatable {
        let presetName: String
        let sets: Int
        /// Groups this log crossed off.
        let finished: [String]
        /// Progress before the log, for Undo.
        let previous: ProgramState
    }

    private(set) var program: ProgramState
    /// One-tap routines, saved apart from the program so Reset Program keeps them.
    private(set) var presets: [Preset]
    var presetSheet: PresetSheet?
    private(set) var quickLog: QuickLogNote?
    /// Saved stretch routines, apart from the program so Reset Program keeps them.
    private(set) var stretchRoutines: [StretchRoutine]
    /// Weights that went up, for the "Going up" line. Saved apart from the
    /// program (`liftWins.v1`), so Reset Program keeps them.
    private(set) var liftWins: [ProgressWin]
    var routineSheet: RoutineSheet?
    var tab: AppTab = .workout
    private(set) var selection = GroupSelection() {
        didSet { if oldValue != selection { reschedulePacing() } }
    }
    private(set) var screen: Screen = .home
    private(set) var session: WorkoutSession?
    /// A workout that was cut off when the app closed, offered on the home screen.
    private(set) var unfinished: SavedWorkout?
    private(set) var stretch: StretchSession?
    /// A cardio session started from the Cardio tab.
    private(set) var cardioRun: CardioRun?
    /// True while the weight sheet is up after the sets.
    var isEnteringWeights = false
    var durationMinutes: Int {
        didSet { defaults.set(durationMinutes, forKey: Keys.duration) }
    }
    /// The last steady cardio length picked on the cardio screen.
    var cardioMinutes: Int {
        didSet { defaults.set(cardioMinutes, forKey: Keys.cardioMinutes) }
    }
    var stretchAfter: Bool {
        didSet { defaults.set(stretchAfter, forKey: Keys.stretchAfter) }
    }
    /// Length of the Stretch tab's automatic routine, in minutes.
    var stretchMinutes: Int {
        didSet { defaults.set(stretchMinutes, forKey: Keys.stretchMinutes) }
    }
    /// Workday pacing: spread the sets across the workday. Saved apart from the
    /// program, so Reset Program keeps it.
    var pacing: PacingSettings {
        didSet {
            guard pacing != oldValue else { return }
            savePacing()
            if pacing.enabled && !oldValue.enabled { RestNotifier.requestPermission() }
            reschedulePacing()
        }
    }
    var showingPacingSettings = false
    /// Quick Log on the home screen. Off until it's turned on in Settings; the
    /// presets stay saved while it's off.
    var quickLogOn: Bool {
        didSet { defaults.set(quickLogOn, forKey: Keys.quickLogOn) }
    }
    /// The home screen's Going up card (this week's wins). Off until it's turned
    /// on in Settings, and even then it shows only once there's a real win. The
    /// cardio log and lifting wins keep saving while it's off.
    var goingUpOn: Bool {
        didSet { defaults.set(goingUpOn, forKey: Keys.goingUpOn) }
    }
    var showingSettings = false
    /// The list of one-tap timers (`QuickTimerStore`).
    var showingTimers = false
    /// The "How OMM works" card has been closed. It only shows before the first workout.
    private(set) var welcomeClosed: Bool {
        didSet { defaults.set(welcomeClosed, forKey: Keys.welcomeClosed) }
    }
    /// The day ("yyyy-MM-dd") a workout was last started, so pacing nudges stop for that day.
    private var pacingStartedDay: String? {
        didSet { defaults.set(pacingStartedDay, forKey: Keys.pacingStartedDay) }
    }
    /// Adds the groups coming up next to the automatic routine.
    var stretchUpcoming: Bool {
        didSet { defaults.set(stretchUpcoming, forKey: Keys.stretchUpcoming) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Keys {
        static let program = "program.v1"
        static let duration = "durationMinutes"
        static let cardioMinutes = "cardioMinutes"
        static let stretchAfter = "stretchAfter"
        static let presets = "presets.v1"
        static let stretchRoutines = "stretchRoutines.v1"
        static let stretchMinutes = "stretchMinutes"
        static let stretchUpcoming = "stretchUpcoming"
        static let pacing = "pacing.v1"
        static let pacingStartedDay = "pacing.startedDay"
        static let liftWins = "liftWins.v1"
        static let quickLogOn = "quickLog.on"
        static let goingUpOn = "goingUp.on"
        static let workout = "workout.v1"
        static let welcomeClosed = "welcome.closed"
    }

    init(defaults: UserDefaults = .standard) {
        if Screenshots.isActive {
            // Sample data in a throwaway store, so screenshots never touch real progress.
            let scratch = UserDefaults(suiteName: "screenshots") ?? defaults
            scratch.removePersistentDomain(forName: "screenshots")
            self.defaults = scratch
            program = Screenshots.screen == "welcome" ? ProgramState() : Screenshots.sampleProgram()
            presets = Screenshots.samplePresets()
            // The home screenshot shows what a new person sees: the extras are off.
            quickLogOn = Screenshots.showsExtras
            goingUpOn = Screenshots.showsExtras
            welcomeClosed = false
            showingSettings = Screenshots.screen == "settings"
            showingTimers = Screenshots.screen == "timers"
            durationMinutes = WorkoutPlan.defaultDuration
            cardioMinutes = Cardio.defaultMinutes
            stretchAfter = true
            stretchRoutines = Screenshots.sampleRoutines()
            liftWins = Screenshots.sampleLiftWins()
            stretchMinutes = StretchPlanner.defaultMinutes
            stretchUpcoming = false
            // Every day is a workday in the screenshots, so the card always shows a plan.
            pacing = PacingSettings(enabled: Screenshots.showsExtras, workdays: Set(1...7), name: "Steve")
            pacingStartedDay = nil
            showingPacingSettings = Screenshots.screen == "pacingsettings"
            openScreenshotScreen()
            return
        }
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.program),
           let saved = try? JSONDecoder().decode(ProgramState.self, from: data) {
            program = saved
        } else {
            program = ProgramState()
        }
        if let data = defaults.data(forKey: Keys.presets),
           let saved = try? JSONDecoder().decode([Preset].self, from: data) {
            presets = saved
        } else {
            presets = []
        }
        quickLogOn = defaults.bool(forKey: Keys.quickLogOn)
        goingUpOn = defaults.bool(forKey: Keys.goingUpOn)
        welcomeClosed = defaults.bool(forKey: Keys.welcomeClosed)
        let storedDuration = defaults.integer(forKey: Keys.duration)
        if WorkoutPlan.durationRange.contains(storedDuration) {
            durationMinutes = storedDuration
        } else {
            // Someone already using OMM keeps the length they've been seeing.
            let length = defaults.object(forKey: Keys.program) == nil
                ? WorkoutPlan.defaultDuration : WorkoutPlan.earlierDefaultDuration
            durationMinutes = length
            defaults.set(length, forKey: Keys.duration)
        }
        // "Add cardio at the end" is gone (2026-12-17): cardio lives in its own tab.
        defaults.removeObject(forKey: "cardioOn")
        let storedCardio = defaults.integer(forKey: Keys.cardioMinutes)
        cardioMinutes = Cardio.sessionRange.contains(storedCardio) ? storedCardio : Cardio.defaultMinutes
        // Stretching is on until it's turned off.
        stretchAfter = defaults.object(forKey: Keys.stretchAfter) as? Bool ?? true
        if let data = defaults.data(forKey: Keys.stretchRoutines),
           let saved = try? JSONDecoder().decode([StretchRoutine].self, from: data) {
            stretchRoutines = saved
        } else {
            stretchRoutines = []
        }
        if let data = defaults.data(forKey: Keys.liftWins),
           let saved = try? JSONDecoder().decode([ProgressWin].self, from: data) {
            liftWins = saved
        } else {
            liftWins = []
        }
        let storedLength = defaults.integer(forKey: Keys.stretchMinutes)
        stretchMinutes = StretchPlanner.lengthChoices.contains(storedLength) ? storedLength : StretchPlanner.defaultMinutes
        stretchUpcoming = defaults.bool(forKey: Keys.stretchUpcoming)
        if let data = defaults.data(forKey: Keys.pacing),
           let saved = try? JSONDecoder().decode(PacingSettings.self, from: data) {
            pacing = saved
        } else {
            pacing = PacingSettings()
        }
        pacingStartedDay = defaults.string(forKey: Keys.pacingStartedDay)
        if let data = defaults.data(forKey: Keys.workout),
           let saved = try? JSONDecoder().decode(SavedWorkout.self, from: data), saved.canResume(now: Date()) {
            unfinished = saved
        }
        selection.fillSuggested(from: program)
        Self.clearSunlightReminders()
    }

    /// Sunlight moved to Do This Now (App HQ, 2026-12-08). Builds that had it
    /// planned reminders a week ahead with ids `sunlight-*`; clear any left.
    /// Its saved log (`sunlight.v1`) is left alone and simply no longer read.
    private static func clearSunlightReminders() {
        UNUserNotificationCenter.current().getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix("sunlight-") }
            if !old.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: old) }
        }
    }

    /// Picks three groups and goes to the screen named by `-screenshots`.
    private func openScreenshotScreen() {
        for key in ["Front", "Hams", "Oblique"] {
            if let group = Catalog.group(key) { toggle(group) }
        }
        switch Screenshots.screen {
        case "workout":
            // Resting after the first superset, then on to set 2 of each.
            startWorkout()
            session?.advance(startingRest: false)
            session?.advance(startingRest: false)
            session?.advance(startingRest: true)
        case "nextset":
            // Inside a superset: no rest yet, straight to the next exercise.
            startWorkout()
            session?.advance(startingRest: false)
            // Hams is on screen: show a picked exercise with its set log.
            if let hams = Catalog.group("Hams") {
                session?.choose("Glute Bridges", for: hams)
                session?.setReps("15", forKey: "Hams|Glute Bridges", set: 0)
            }
        case "pacedworkout":
            // Four hours of workday left, so the rest timer is paced.
            startWorkout(pacingEnd: Date().addingTimeInterval(4 * 3600))
            session?.advance(startingRest: false)
            session?.advance(startingRest: false)
        case "resume":
            // A workout that was cut off while resting before the second superset.
            startWorkout()
            for resting in [false, false, true] { session?.advance(startingRest: resting) }
            unfinished = session?.snapshot()
            session?.stop()
            session = nil
            screen = .home
        case "howto":
            // Mid chest has the how-to drawings; the workout row opens the first one.
            // The sample program has Mid crossed out, so reopen it and train only Mid.
            program.progress["Mid"] = 0
            selection.clear()
            if let mid = Catalog.group("Mid") { toggle(mid) }
            startWorkout()
        case "weights":
            startWorkout()
            session?.toggleWeight("100", forKey: "Hams|Romanian Deadlift (Barbell/Dumbbell)")
            // Front (first card) has a pick, so the sheet opens on the short version.
            if let front = Catalog.group("Front") {
                session?.choose("Dumbbell Shoulder Press", for: front)
                for (set, reps) in ["12", "10", "9"].enumerated() {
                    session?.setReps(reps, forKey: "Front|Dumbbell Shoulder Press", set: set)
                }
            }
            while let current = session, !current.isLastStep {
                current.advance(startingRest: false)
            }
            nextSet()
        case "cardio":
            startCardio()
            cardioRun?.startSteady()
        case "intervals":
            // The cardio screen starts the Norwegian 4x4 itself when it appears.
            startCardio()
        case "swim", "swimming":
            // The cardio screen starts the sample swim itself for "swimming".
            startCardio(suggested: .swim)
        case "cardiotab", "cardiolog":
            selection.clear()
            tab = .cardio
        case "stretch":
            startStretch(areas: ["Shoulders", "Thighs", "Core"], afterWorkout: true)
            stretch?.startHold()
        case "stretchtab":
            selection.clear()
            tab = .stretch
        case "routine":
            selection.clear()
            tab = .stretch
            if let routine = stretchRoutines.first { routineSheet = .edit(routine) }
        case "quicklog":
            if let preset = presets.first { logPreset(preset) }
        case "preset":
            if let preset = presets.first { presetSheet = .edit(preset) }
        case "complete":
            screen = .complete(days: 41)
        default:
            break
        }
    }

    // MARK: Home

    var canStart: Bool {
        !selection.isEmpty
    }

    func toggle(_ group: MuscleGroup) {
        guard !program.isDone(group) else { return }
        selection.toggle(group)
    }

    func startWorkout() {
        startWorkout(pacingEnd: nil)
    }

    /// The recommended next lift: one upper, one lower and one core group,
    /// picked by `NextGroups` the same way the home grid fills itself in.
    var recommendedGroups: [MuscleGroup] {
        NextGroups.picks(in: program)
    }

    /// "Jump into recommended next lift" on the home screen, and a tap on a
    /// "time to start your workout" notification: picks the recommended groups
    /// and opens the workout on its first set, at the saved duration. Does
    /// nothing while a workout, a stretch or the weight sheet is already up.
    func startRecommendedWorkout() {
        guard screen == .home, session == nil, !isEnteringWeights else { return }
        // A workout that was cut off comes first.
        let resuming = currentUnfinished != nil
        guard resuming || !recommendedGroups.isEmpty else { return }
        presetSheet = nil
        routineSheet = nil
        showingSettings = false
        showingPacingSettings = false
        showingTimers = false
        tab = .workout
        if resuming {
            resumeWorkout()
            return
        }
        selection.clear()
        selection.fillSuggested(from: program)
        startWorkout()
    }

    /// `pacingEnd` stands in for the end of work (screenshots only).
    private func startWorkout(pacingEnd: Date?) {
        let keys = selection.orderedKeys
        guard !keys.isEmpty else { return }
        let now = Date()
        quickLog = nil
        program.markStarted(at: now)
        save()
        let plan = WorkoutPlan(groupKeys: keys, durationMinutes: durationMinutes)
        let target = pacingEnd.map { WorkoutSession.PacingTarget(end: $0, minRestMinutes: pacing.minRestMinutes) }
            ?? pacingTarget(now: now)
        unfinished = nil
        attach(WorkoutSession(plan: plan, pacing: target))
        saveSession()
        screen = .workout
        RestNotifier.requestPermission()
        // Today's pacing nudges stop once a workout starts.
        pacingStartedDay = DayKey.string(for: now)
        reschedulePacing()
    }

    // MARK: Picking a workout back up

    /// The cut-off workout, unless it has gone stale.
    var currentUnfinished: SavedWorkout? {
        guard let unfinished, unfinished.canResume(now: Date()) else { return nil }
        return unfinished
    }

    /// "Resume": back to the same set, with the rest still counting down, or to
    /// the weight sheet if the sets were done.
    func resumeWorkout() {
        guard session == nil, let saved = currentUnfinished else { return }
        unfinished = nil
        quickLog = nil
        attach(WorkoutSession(saved: saved))
        screen = .workout
        if saved.isFinished { isEnteringWeights = true }
    }

    /// "Discard": sets that were already counted stay counted.
    func discardUnfinished() {
        unfinished = nil
        RestNotifier.cancel()
        clearSavedSession()
    }

    private func attach(_ newSession: WorkoutSession) {
        newSession.onChange = { [weak self] in self?.saveSession() }
        session = newSession
    }

    private func saveSession() {
        guard let session, let data = try? JSONEncoder().encode(session.snapshot()) else { return }
        defaults.set(data, forKey: Keys.workout)
    }

    private func clearSavedSession() {
        defaults.removeObject(forKey: Keys.workout)
    }

    // MARK: Workday pacing

    /// Sets in the workout picked on the home grid (usually 3 groups × 3 sets).
    var pacingSets: Int {
        selection.orderedKeys.count * WorkoutPlan.setsPerGroup
    }

    /// True once a workout was started, or sets were logged, today.
    func startedToday(now: Date = Date()) -> Bool {
        let today = DayKey.string(for: now)
        return pacingStartedDay == today || (program.dailySets[today] ?? 0) > 0
    }

    func pacingStatus(now: Date = Date()) -> WorkdayPacing.Status {
        WorkdayPacing.status(settings: pacing, sets: pacingSets,
                             startedToday: startedToday(now: now), now: now)
    }

    /// The end of work, when a workout started now should be paced to it.
    private func pacingTarget(now: Date) -> WorkoutSession.PacingTarget? {
        guard pacing.enabled, pacing.isWorkday(now),
              let end = pacing.workEnd.date(on: now), now < end else { return nil }
        return WorkoutSession.PacingTarget(end: end, minRestMinutes: pacing.minRestMinutes)
    }

    /// Re-plans the pacing nudges. Runs when settings or the picks change, when
    /// a workout starts, and when the app comes forward.
    func reschedulePacing(now: Date = Date()) {
        guard !Screenshots.isActive else { return }
        let reminders = WorkdayPacing.plan(settings: pacing, sets: pacingSets,
                                           skipToday: startedToday(now: now) || program.isComplete, now: now)
        PacingNotifier.replace(with: program.isComplete ? [] : reminders)
    }

    func resetProgram() {
        program = ProgramState()
        discardUnfinished()
        selection.clear()
        selection.fillSuggested(from: program)
        quickLog = nil
        save()
    }

    /// "How OMM works" shows until it's closed or the first workout starts.
    var showsWelcome: Bool {
        !welcomeClosed && program.startDate == nil
    }

    func closeWelcome() {
        welcomeClosed = true
    }

    // MARK: Presets

    /// Adds a new preset or replaces the saved one with the same id.
    func savePreset(_ preset: Preset) {
        if let index = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[index] = preset
        } else {
            presets.append(preset)
        }
        savePresets()
    }

    func deletePreset(_ preset: Preset) {
        presets.removeAll { $0.id == preset.id }
        savePresets()
    }

    /// The one-tap "Log": a set for each exercise's group, then a note with Undo.
    func logPreset(_ preset: Preset) {
        let before = program
        program.recordPreset(preset, at: Date())
        save()
        let finished = preset.setsByGroup.map(\.group).filter { !before.isDone($0) && program.isDone($0) }
        quickLog = QuickLogNote(presetName: preset.name, sets: preset.totalSets,
                                finished: finished.map { "\($0.area) · \($0.name)" }, previous: before)
        selection.removeCompleted(in: program)
        selection.fillSuggested(from: program)
        if program.isComplete {
            screen = .complete(days: DayKey.daysInclusive(from: program.startDate ?? Date(), to: Date()))
        }
    }

    func undoQuickLog() {
        guard let quickLog else { return }
        program = quickLog.previous
        selection.fillSuggested(from: program)
        self.quickLog = nil
        save()
        screen = .home
    }

    func dismissQuickLog() {
        quickLog = nil
    }

    func goHome() {
        selection.clear()
        selection.fillSuggested(from: program)
        screen = .home
    }

    // MARK: Workout

    /// "Start Rest" after a superset: move to the next one and rest first.
    func startRest() {
        guard let session else { return }
        if session.isLastStep {
            finishSets()
        } else {
            session.advance(startingRest: true)
        }
    }

    /// "Next Set", "Skip Rest" or "Finish": move on without a rest.
    func nextSet() {
        guard let session else { return }
        if session.isLastStep {
            finishSets()
        } else {
            session.advance(startingRest: false)
        }
    }

    /// Leaves during the sets without recording anything.
    func endWorkoutEarly() {
        session?.stop()
        session = nil
        clearSavedSession()
        selection.removeCompleted(in: program)
        selection.fillSuggested(from: program)
        screen = .home
    }

    /// The last set is done: record it, then the weight sheet.
    private func finishSets() {
        guard let session, !session.isFinished else { return }
        session.finish()
        let now = Date()
        program.recordWorkout(groupKeys: session.plan.groupKeys, setsPerGroup: WorkoutPlan.setsPerGroup,
                              dayKey: DayKey.string(for: now))
        program.markTrained(groupKeys: session.plan.groupKeys, at: now)
        save()
        isEnteringWeights = true
    }

    // MARK: One-tap timers

    /// A tap on the evening "name your timers" reminder. Anything already on
    /// screen comes first.
    func openTimers() {
        guard screen == .home, session == nil, !isEnteringWeights else { return }
        presetSheet = nil
        routineSheet = nil
        showingSettings = false
        showingPacingSettings = false
        tab = .workout
        showingTimers = true
    }

    // MARK: Cardio

    /// Opens the cardio screen from the Cardio tab, with today's pick chosen.
    func startCardio(suggested: CardioKind? = nil) {
        guard screen == .home else { return }
        cardioRun = CardioRun(minutes: min(max(cardioMinutes, Cardio.sessionRange.lowerBound), Cardio.sessionRange.upperBound),
                              suggested: suggested)
        screen = .cardio
        RestNotifier.requestPermission()
    }

    /// "Back", "Skip Log", or after the log card: back to the Cardio tab.
    func finishCardio() {
        if let run = cardioRun { cardioMinutes = run.minutes }
        cardioRun?.stop()
        cardioRun = nil
        tab = .cardio
        screen = .home
    }

    /// "Save & Continue" on the weight sheet: weights, reps and "too heavy"
    /// ticks by weight key. Then stretching, if it's on.
    func saveWeights(_ weights: [String: String], reps: [String: [Int]], tooHeavy: Set<String>) {
        let now = Date()
        // Exercises picked on the workout screen: a blank weight there means bodyweight.
        let picked = Set((session?.chosenExercises ?? [:]).map { "\($0.key)|\($0.value)" })
        for (key, value) in weights {
            if let win = GoingUp.liftWin(key: key, old: program.weights[key], new: value, date: now) {
                liftWins.append(win)
            }
            program.setWeight(value, forKey: key)
            let blank = value.trimmingCharacters(in: .whitespaces).isEmpty
            let logged = blank && picked.contains(key) && !(reps[key] ?? []).isEmpty ? LiftLog.bodyweight : value
            program.logLift(forKey: key, weight: logged, reps: reps[key] ?? [], tooHeavy: tooHeavy.contains(key))
        }
        save()
        saveLiftWins(now: now)
        isEnteringWeights = false
        let areas = session?.plan.areas ?? []
        session = nil
        clearSavedSession()
        selection.clear()
        selection.fillSuggested(from: program)
        if stretchAfter && !areas.isEmpty {
            startStretch(areas: areas, afterWorkout: true)
        } else {
            showHomeOrComplete()
        }
    }

    // MARK: Stretching

    func startStretch(areas: [String], afterWorkout: Bool = false) {
        startStretch(steps: Stretches.routine(areas: areas), title: nil, afterWorkout: afterWorkout)
    }

    func startStretch(steps: [StretchStep], title: String?, afterWorkout: Bool = false) {
        guard !steps.isEmpty else { return }
        stretch = StretchSession(steps: steps, title: title, afterWorkout: afterWorkout)
        screen = .stretch
    }

    func startRoutine(_ routine: StretchRoutine) {
        startStretch(steps: routine.steps, title: routine.name)
    }

    /// "For you today": stretches for what was trained today and yesterday,
    /// plus what's coming up next when the switch is on (or when nothing was
    /// trained lately, so there's always something to start).
    func todayStretch(now: Date = Date()) -> TodayStretch {
        let sore = StretchPlanner.soreGroups(in: program, now: now)
        var upcoming: [MuscleGroup] = []
        if stretchUpcoming || sore.isEmpty {
            upcoming = StretchPlanner.upcomingGroups(in: program, picked: selection.orderedKeys, excluding: sore)
        }
        var targets = sore + upcoming
        if targets.isEmpty {
            // Program finished and nothing trained lately: a little of everything.
            targets = Catalog.rows.compactMap { $0.groups.first }
        }
        return TodayStretch(sore: sore, upcoming: upcoming,
                            steps: StretchPlanner.routine(for: targets, minutes: stretchMinutes))
    }

    /// What the switch would add, shown under it even while it's off.
    func upcomingStretchGroups(now: Date = Date()) -> [MuscleGroup] {
        StretchPlanner.upcomingGroups(in: program, picked: selection.orderedKeys,
                                      excluding: StretchPlanner.soreGroups(in: program, now: now))
    }

    func saveRoutine(_ routine: StretchRoutine) {
        if let index = stretchRoutines.firstIndex(where: { $0.id == routine.id }) {
            stretchRoutines[index] = routine
        } else {
            stretchRoutines.append(routine)
        }
        saveStretchRoutines()
    }

    func deleteRoutine(_ routine: StretchRoutine) {
        stretchRoutines.removeAll { $0.id == routine.id }
        saveStretchRoutines()
    }

    func endStretch() {
        let afterWorkout = stretch?.afterWorkout ?? false
        stretch?.stop()
        stretch = nil
        if afterWorkout {
            showHomeOrComplete()
        } else {
            screen = .home
        }
    }

    /// Catches the timers up after the app comes back from the background.
    func refreshTimers() {
        session?.refresh()
        stretch?.refresh()
        cardioRun?.refresh()
        reschedulePacing()
    }

    private func showHomeOrComplete() {
        if program.isComplete {
            screen = .complete(days: DayKey.daysInclusive(from: program.startDate ?? Date(), to: Date()))
        } else {
            screen = .home
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(program) {
            defaults.set(data, forKey: Keys.program)
        }
    }

    private func savePacing() {
        guard !Screenshots.isActive else { return }
        if let data = try? JSONEncoder().encode(pacing) {
            defaults.set(data, forKey: Keys.pacing)
        }
    }

    private func saveStretchRoutines() {
        if let data = try? JSONEncoder().encode(stretchRoutines) {
            defaults.set(data, forKey: Keys.stretchRoutines)
        }
    }

    /// Keeps the last 30 days of lift wins.
    private func saveLiftWins(now: Date) {
        liftWins.removeAll { $0.date < now.addingTimeInterval(-30 * 86_400) }
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(liftWins) else { return }
        defaults.set(data, forKey: Keys.liftWins)
    }

    private func savePresets() {
        if let data = try? JSONEncoder().encode(presets) {
            defaults.set(data, forKey: Keys.presets)
        }
    }
}
