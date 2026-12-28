import Foundation
import Observation
import OMMKit

/// One workout in progress: which set is on screen and the rest timer. The
/// sets of a superset run back to back; the rest comes after the whole superset
/// (Steve, 2026-12-14).
/// Cardio lives in its own tab (`CardioRun`), never inside a workout.
@Observable
@MainActor
final class WorkoutSession {
    /// The rest timer's plus and minus buttons move it this many seconds.
    static let restStep = 15
    /// The step while rests are paced to the end of work, where 15 seconds is too fine.
    static let pacedRestStep = 60
    static let maxExtraRest = 600

    /// Workday pacing: spread the rests so the workout ends when work does.
    struct PacingTarget: Equatable {
        let end: Date
        /// Rests never get shorter than this, even when running late.
        let minRestMinutes: Int
    }

    let plan: WorkoutPlan
    /// Set when the workout started during the workday with pacing on.
    let pacing: PacingTarget?
    /// Paced rest is the default when there is a pacing target; one tap switches to the normal rest.
    private(set) var usePacedRest = true
    let rest = Countdown()
    private(set) var index = 0
    private(set) var isFinished = false
    /// The rest that's running: its length before any +/- change, and whether it was paced.
    private(set) var activeRest: (base: Int, paced: Bool)?
    /// Called after every change, so the workout can be saved.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Seconds added to or taken off the suggested rest, for this workout only.
    private(set) var restAdjustment = 0
    /// Weights picked from a suggestion before lifting: weight key → pounds.
    /// They prefill the weight sheet.
    private(set) var plannedWeights: [String: String] = [:]
    /// The exercise you're doing for each group: group key → exercise. Picked
    /// with a tap on the workout screen; sets 2 and 3 keep it.
    private(set) var chosenExercises: [String: String] = [:]
    /// Reps typed on the workout screen: weight key → one entry per set ("" if
    /// not typed). They prefill the weight sheet.
    private(set) var loggedReps: [String: [String]] = [:]

    init(plan: WorkoutPlan, pacing: PacingTarget? = nil) {
        self.plan = plan
        self.pacing = pacing
    }

    /// Picks up a workout saved before the app was closed.
    init(saved: SavedWorkout) {
        plan = saved.plan
        if let end = saved.pacingEnd {
            pacing = PacingTarget(end: end, minRestMinutes: saved.pacingMinRestMinutes ?? PacingSettings().minRestMinutes)
        } else {
            pacing = nil
        }
        usePacedRest = saved.usePacedRest
        index = saved.index
        isFinished = saved.isFinished
        restAdjustment = saved.restAdjustment
        plannedWeights = saved.plannedWeights
        chosenExercises = saved.chosenExercises
        loggedReps = saved.loggedReps
        if let saved = saved.rest {
            activeRest = (saved.base, saved.paced)
            rest.restore(endsAt: saved.endsAt, total: saved.total, title: Self.restOverTitle, body: restOverBody)
        }
    }

    /// Everything needed to pick this workout up again.
    func snapshot(now: Date = Date()) -> SavedWorkout {
        var savedRest: SavedWorkout.Rest?
        if let running = rest.running, let activeRest {
            savedRest = .init(endsAt: running.endsAt, total: running.total, base: activeRest.base, paced: activeRest.paced)
        }
        return SavedWorkout(groupKeys: plan.groupKeys, durationMinutes: plan.durationMinutes, index: index,
                            isFinished: isFinished, rest: savedRest, restAdjustment: restAdjustment,
                            usePacedRest: usePacedRest, pacingEnd: pacing?.end,
                            pacingMinRestMinutes: pacing?.minRestMinutes, plannedWeights: plannedWeights,
                            chosenExercises: chosenExercises, loggedReps: loggedReps, savedAt: now)
    }

    var step: WorkoutPlan.Step {
        plan.steps[index]
    }

    var group: MuscleGroup? {
        Catalog.group(step.groupKey)
    }

    var isLastStep: Bool {
        index >= plan.steps.count - 1
    }

    var isResting: Bool {
        rest.isRunning
    }

    /// The set on screen ends its superset, and a rest follows.
    var isRestNext: Bool {
        plan.endsSuperset(index) && !isLastStep
    }

    /// A rest is running, just ended, or is still to come.
    var hasRest: Bool {
        rest.state != .idle || plan.restsAfter(index) > 0
    }

    /// The group after the one on screen, or nil on the last set.
    var nextGroup: MuscleGroup? {
        isLastStep ? nil : Catalog.group(plan.steps[index + 1].groupKey)
    }

    /// "superset", or "set" when only one group is picked.
    var roundWord: String {
        plan.groupKeys.count > 1 ? "superset" : "set"
    }

    /// The rest to use now: the suggested (or paced) rest plus any change.
    var restSeconds: Int {
        max(0, baseRestSeconds() + restAdjustment)
    }

    /// The rest before any change: the one running, or else the next one. Paced
    /// when pacing is on, else the plan's.
    func baseRestSeconds(now: Date = Date()) -> Int {
        if isResting, let activeRest { return activeRest.base }
        guard isPaced(now: now) else { return plan.restSeconds }
        // The rest after this superset, if each of its sets left takes about a minute.
        let setsFirst = plan.setsToSupersetEnd(index)
        let start = now.addingTimeInterval(TimeInterval(setsFirst * WorkdayPacing.minutesPerSet * 60))
        return pacedRest(setsLeft: plan.steps.count - index - setsFirst, restsLeft: plan.restsAfter(index), from: start)
            ?? plan.restSeconds
    }

    /// Pacing applies to the running rest, or to the next one: there's a target,
    /// work isn't over and it's switched on.
    func isPaced(now: Date = Date()) -> Bool {
        if isResting, let activeRest { return activeRest.paced }
        return canPace(now: now) && usePacedRest
    }

    /// Whether the paced/normal switch makes sense now: there's a rest to come.
    func canPace(now: Date = Date()) -> Bool {
        guard let pacing, plan.restsAfter(index) > 0 else { return false }
        return now < pacing.end
    }

    /// Seconds per rest so the `setsLeft` sets after it, and the `restsLeft` rests
    /// (this one included), end at the end of work. Never under the minimum rest
    /// or the plan's normal rest.
    private func pacedRest(setsLeft: Int, restsLeft: Int, from start: Date) -> Int? {
        guard let pacing, setsLeft > 0, start < pacing.end,
              let seconds = WorkdayPacing.restSeconds(from: start, until: pacing.end, setsLeft: setsLeft,
                                                      restsLeft: restsLeft, cardioMinutes: plan.cardioMinutes)
        else { return nil }
        return max(seconds, pacing.minRestMinutes * 60, plan.restSeconds)
    }

    /// The plus and minus step: a minute while paced, else 15 seconds.
    var adjustStep: Int {
        isPaced() ? Self.pacedRestStep : Self.restStep
    }

    /// Switches between paced and normal rest for the rests to come. Clears any +/- change.
    func setPacedRest(_ on: Bool) {
        guard usePacedRest != on else { return }
        usePacedRest = on
        restAdjustment = 0
        onChange?()
    }

    /// "4 / 9"
    var progressLabel: String {
        "\(index + 1) / \(plan.steps.count)"
    }

    /// Moves to the next set, resting first if asked.
    func advance(startingRest: Bool) {
        rest.cancel()
        activeRest = nil
        guard !isLastStep else { return }
        index += 1
        if startingRest { beginRest() }
        onChange?()
    }

    /// Ends the rest early. The set it was leading up to stays on screen.
    func skipRest() {
        rest.cancel()
        activeRest = nil
        onChange?()
    }

    /// Changes the rest for the rest of this workout, including one running now.
    func adjustRest(by delta: Int) {
        let target = min(Self.maxExtraRest, max(-baseRestSeconds(), restAdjustment + delta))
        let applied = target - restAdjustment
        guard applied != 0 else { return }
        restAdjustment = target
        rest.adjust(by: applied)
        onChange?()
    }

    func resetRest() {
        adjustRest(by: -restAdjustment)
    }

    /// Roughly when the sets end, at the current rest.
    func estimatedFinish(now: Date) -> Date {
        let seconds = (rest.secondsLeft(now: now) ?? 0)
            + WorkoutPlan.secondsPerSet
            + plan.setsAfter(index) * WorkoutPlan.secondsPerSet
            + plan.restsAfter(index) * restSeconds
        return now.addingTimeInterval(TimeInterval(seconds))
    }

    /// Fills the weight sheet with a suggested weight, or clears it on a second tap.
    func toggleWeight(_ pounds: String, forKey key: String) {
        plannedWeights[key] = plannedWeights[key] == pounds ? nil : pounds
        onChange?()
    }

    /// The exercise picked for a group, if any.
    func chosenExercise(for group: MuscleGroup) -> String? {
        chosenExercises[group.key]
    }

    /// Picks the exercise you're doing for a group, or clears it on a second tap.
    func choose(_ exercise: String, for group: MuscleGroup) {
        chosenExercises[group.key] = chosenExercises[group.key] == exercise ? nil : exercise
        onChange?()
    }

    /// Sets the weight for today from the workout screen (blank clears it).
    func setWeight(_ pounds: String, forKey key: String) {
        let trimmed = pounds.trimmingCharacters(in: .whitespaces)
        plannedWeights[key] = trimmed.isEmpty ? nil : pounds
        onChange?()
    }

    /// Reps typed for one set (0-based) of an exercise.
    func reps(forKey key: String, set: Int) -> String {
        guard let sets = loggedReps[key], sets.indices.contains(set) else { return "" }
        return sets[set]
    }

    func setReps(_ value: String, forKey key: String, set: Int) {
        guard (0..<WorkoutPlan.setsPerGroup).contains(set) else { return }
        var sets = loggedReps[key] ?? Array(repeating: "", count: WorkoutPlan.setsPerGroup)
        sets[set] = value
        loggedReps[key] = sets
        onChange?()
    }

    /// The sets are done: stop the timer.
    func finish() {
        rest.cancel()
        activeRest = nil
        isFinished = true
        onChange?()
    }

    func stop() {
        rest.cancel()
    }

    /// Catches up after the app comes back from the background.
    func refresh(now: Date = Date()) {
        rest.refresh(now: now)
    }

    private static let restOverTitle = "Rest is over"

    /// Names the set that's on screen, and the exercise picked for it.
    private var restOverBody: String {
        guard let group else { return "Time for your next set." }
        let exercise = chosenExercise(for: group).map { " (\(ExerciseText.split($0).title))" } ?? ""
        return "Up next: \(group.area) · \(group.name)\(exercise), set \(step.set) of \(WorkoutPlan.setsPerGroup)."
    }

    /// Starts the rest before the superset that's now on screen.
    private func beginRest() {
        var base = plan.restSeconds
        var paced = false
        let now = Date()
        if isPacedForRest(now: now),
           let seconds = pacedRest(setsLeft: plan.steps.count - index, restsLeft: plan.restsAfter(index) + 1, from: now) {
            // Recalculated from the clock at each rest, so a slow superset shortens the rests after it.
            base = seconds
            paced = true
        }
        activeRest = (base, paced)
        rest.start(seconds: max(0, base + restAdjustment), title: Self.restOverTitle, body: restOverBody)
    }

    /// Pacing for the rest that starts now (the next set is already on screen).
    private func isPacedForRest(now: Date) -> Bool {
        guard usePacedRest, let pacing else { return false }
        return now < pacing.end
    }
}
