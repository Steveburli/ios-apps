import Foundation
import Observation
import OMMKit

/// One workout in progress: which set is on screen, the rest timer, and the
/// cardio block at the end.
@Observable
@MainActor
final class WorkoutSession {
    enum Phase: Equatable {
        case sets
        case cardio
    }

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
    let cardio = Countdown()
    /// The interval timer, when the cardio block runs one instead of a steady countdown.
    let intervals = IntervalRunner()
    private(set) var index = 0
    private(set) var phase: Phase = .sets
    private(set) var isFinished = false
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

    /// The rest to use now: the suggested (or paced) rest plus any change.
    var restSeconds: Int {
        max(0, baseRestSeconds() + restAdjustment)
    }

    /// The rest before any change: paced when pacing is on, else the plan's.
    func baseRestSeconds(now: Date = Date()) -> Int {
        guard isPaced(now: now) else { return plan.restSeconds }
        // The rest after the set on screen, if it's finished about a minute from now.
        let setsLeft = plan.steps.count - index - 1
        return pacedRest(setsLeft: setsLeft, from: now.addingTimeInterval(TimeInterval(WorkdayPacing.minutesPerSet * 60)))
            ?? plan.restSeconds
    }

    /// Pacing applies: there's a target, work isn't over and it's switched on.
    func isPaced(now: Date = Date()) -> Bool {
        canPace(now: now) && usePacedRest
    }

    /// Whether the paced/normal switch makes sense now.
    func canPace(now: Date = Date()) -> Bool {
        guard let pacing, !isLastStep else { return false }
        return now < pacing.end
    }

    /// Seconds per rest so the `setsLeft` sets after it, and their rests, end at the
    /// end of work. Never under the minimum rest or the plan's normal rest.
    private func pacedRest(setsLeft: Int, from start: Date) -> Int? {
        guard let pacing, setsLeft > 0, start < pacing.end,
              let seconds = WorkdayPacing.restSeconds(from: start, until: pacing.end, setsLeft: setsLeft,
                                                      restsLeft: setsLeft, cardioMinutes: plan.cardioMinutes)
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
    }

    /// "4 / 9"
    var progressLabel: String {
        "\(index + 1) / \(plan.steps.count)"
    }

    func advance(startingRest: Bool) {
        rest.cancel()
        guard !isLastStep else { return }
        index += 1
        if startingRest { beginRest() }
    }

    /// Changes the rest for the rest of this workout, including one running now.
    func adjustRest(by delta: Int) {
        let target = min(Self.maxExtraRest, max(-baseRestSeconds(), restAdjustment + delta))
        let applied = target - restAdjustment
        guard applied != 0 else { return }
        restAdjustment = target
        rest.adjust(by: applied)
    }

    func resetRest() {
        adjustRest(by: -restAdjustment)
    }

    /// Roughly when everything ends, cardio included, at the current rest.
    func estimatedFinish(now: Date) -> Date {
        var seconds = rest.secondsLeft(now: now) ?? 0
        if phase == .sets {
            seconds += WorkoutPlan.secondsPerSet
                + plan.setsAfter(index) * (restSeconds + WorkoutPlan.secondsPerSet)
                + plan.cardioMinutes * 60
        }
        return now.addingTimeInterval(TimeInterval(seconds))
    }

    /// Fills the weight sheet with a suggested weight, or clears it on a second tap.
    func toggleWeight(_ pounds: String, forKey key: String) {
        plannedWeights[key] = plannedWeights[key] == pounds ? nil : pounds
    }

    /// The exercise picked for a group, if any.
    func chosenExercise(for group: MuscleGroup) -> String? {
        chosenExercises[group.key]
    }

    /// Picks the exercise you're doing for a group, or clears it on a second tap.
    func choose(_ exercise: String, for group: MuscleGroup) {
        chosenExercises[group.key] = chosenExercises[group.key] == exercise ? nil : exercise
    }

    /// Sets the weight for today from the workout screen (blank clears it).
    func setWeight(_ pounds: String, forKey key: String) {
        let trimmed = pounds.trimmingCharacters(in: .whitespaces)
        plannedWeights[key] = trimmed.isEmpty ? nil : pounds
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
    }

    /// The sets are done: stop the timer.
    func finish() {
        rest.cancel()
        isFinished = true
    }

    func showCardio() {
        phase = .cardio
    }

    func startCardio() {
        cardio.start(seconds: plan.cardioMinutes * 60, title: "Cardio is done",
                     body: "Nice work. Log your weights next.")
    }

    func stop() {
        rest.cancel()
        cardio.cancel()
        intervals.stop()
    }

    /// Catches up after the app comes back from the background.
    func refresh(now: Date = Date()) {
        rest.refresh(now: now)
        cardio.refresh(now: now)
        intervals.refresh(now: now)
    }

    private func beginRest() {
        let body: String
        if let group {
            let exercise = chosenExercise(for: group).map { " (\(ExerciseText.split($0).title))" } ?? ""
            body = "Up next: \(group.area) · \(group.name)\(exercise), set \(step.set) of \(WorkoutPlan.setsPerGroup)."
        } else {
            body = "Time for your next set."
        }
        var seconds = restSeconds
        let now = Date()
        if isPacedForRest(now: now), let paced = pacedRest(setsLeft: plan.steps.count - index, from: now) {
            // Recalculated from the clock at each rest, so a slow set shortens the rests after it.
            seconds = max(0, paced + restAdjustment)
        }
        rest.start(seconds: seconds, title: "Rest is over", body: body)
    }

    /// Pacing for the rest that starts now (the next set is already on screen).
    private func isPacedForRest(now: Date) -> Bool {
        guard usePacedRest, let pacing else { return false }
        return now < pacing.end
    }
}
