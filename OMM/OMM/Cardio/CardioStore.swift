import Foundation
import Observation
import OMMKit

/// Cardio history (for the "Try a little more" goals), saved interval timers,
/// the Cardio tab's weekly goals and the triathlon you're training for. All are
/// saved apart from the program (`cardioLog.v1`, `intervalPlans.v1`,
/// `cardioGoals.v1`, `triRace.v1`), so Reset Program keeps them.
@Observable
@MainActor
final class CardioStore {
    /// The log card: after a cardio block, or from the home screen's Log cardio button.
    struct LogRequest: Identifiable {
        let id = UUID()
        var activity: CardioActivity?
        var minutes: Int
        /// Called after Save or Skip (the cardio step moves on to the weights).
        var onDone: (() -> Void)?
    }

    private(set) var log: CardioLog
    /// Your own interval timers. The Norwegian 4x4 is built in and not in this list.
    private(set) var customPlans: [IntervalPlan]
    var logRequest: LogRequest?
    /// Your own planned swims. The steady 30 minutes is built in and not in this list.
    private(set) var customSwims: [SwimPlan]
    /// Weekly targets and the rotation for Today's pick.
    var goals: CardioGoals {
        didSet { if goals != oldValue { saveValue(goals, forKey: Self.goalsKey) } }
    }
    /// The triathlon you're training for, if any.
    var race: TriRace? {
        didSet {
            guard race != oldValue else { return }
            if let race { saveValue(race, forKey: Self.raceKey) } else if !Screenshots.isActive { defaults.removeObject(forKey: Self.raceKey) }
        }
    }
    /// The interval editor: a new timer, or a saved one to change.
    var editingPlan: IntervalPlan?

    @ObservationIgnored private let defaults: UserDefaults
    private nonisolated static let logKey = "cardioLog.v1"
    private nonisolated static let plansKey = "intervalPlans.v1"
    private nonisolated static let swimsKey = "swimPlans.v1"
    private nonisolated static let goalsKey = "cardioGoals.v1"
    private nonisolated static let raceKey = "triRace.v1"

    init(defaults: UserDefaults = .standard) {
        if Screenshots.isActive {
            self.defaults = UserDefaults(suiteName: "screenshots") ?? defaults
            log = Screenshots.sampleCardioLog()
            customPlans = [IntervalPlan(name: "Tabata", hard: 20, easy: 10, rounds: 8)]
            customSwims = [SwimPlan(name: "Tuesday hard swim", parts: SwimPlan.intervalParts(minutes: 30))]
            goals = .attia
            race = TriRace(date: Date().addingTimeInterval(10 * 7 * 86_400), distance: .olympic)
            if Screenshots.screen == "cardiolog" {
                logRequest = LogRequest(activity: CardioActivity.named("Swimming"), minutes: 30)
            }
            return
        }
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.logKey),
           let saved = try? JSONDecoder().decode(CardioLog.self, from: data) {
            log = saved
        } else {
            log = CardioLog()
        }
        if let data = defaults.data(forKey: Self.plansKey),
           let saved = try? JSONDecoder().decode([IntervalPlan].self, from: data) {
            customPlans = saved
        } else {
            customPlans = []
        }
        customSwims = Self.load([SwimPlan].self, key: Self.swimsKey, from: defaults) ?? []
        goals = Self.load(CardioGoals.self, key: Self.goalsKey, from: defaults) ?? .attia
        race = Self.load(TriRace.self, key: Self.raceKey, from: defaults)
    }

    /// The built-in timer first, then your own.
    var allPlans: [IntervalPlan] {
        [IntervalPlan.norwegian4x4] + customPlans
    }

    func goal(for activity: CardioActivity) -> CardioGoal? {
        log.goal(for: activity)
    }

    /// Saves a session. The goal shown for it is stored with it, so next
    /// time's goal only goes up after a hit.
    func add(activity: CardioActivity, minutes: Int, amount: Double?, date: Date = Date()) {
        let goal = log.goal(for: activity)?.target
        log.add(CardioEntry(activity: activity.name, date: date, minutes: max(0, minutes),
                            amount: amount.map { activity.measure.rounded($0) }, goal: goal))
        save()
    }

    func wins(now: Date = Date()) -> [ProgressWin] {
        log.wins(now: now)
    }

    func savePlan(_ plan: IntervalPlan) {
        var plan = plan
        plan.name = plan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if plan.name.isEmpty { plan.name = "My intervals" }
        if let index = customPlans.firstIndex(where: { $0.id == plan.id }) {
            customPlans[index] = plan
        } else {
            customPlans.append(plan)
        }
        savePlans()
    }

    func deletePlan(_ plan: IntervalPlan) {
        customPlans.removeAll { $0.id == plan.id }
        savePlans()
    }

    // MARK: Planned swims

    /// The built-in swim first, then your own.
    var allSwims: [SwimPlan] {
        [SwimPlan.steady30] + customSwims
    }

    func saveSwim(_ plan: SwimPlan) {
        var plan = plan
        plan.name = plan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if plan.name.isEmpty { plan.name = "My swim" }
        if let index = customSwims.firstIndex(where: { $0.id == plan.id }) {
            customSwims[index] = plan
        } else {
            customSwims.append(plan)
        }
        saveValue(customSwims, forKey: Self.swimsKey)
    }

    func deleteSwim(_ plan: SwimPlan) {
        customSwims.removeAll { $0.id == plan.id }
        saveValue(customSwims, forKey: Self.swimsKey)
    }

    // MARK: One-tap timers

    /// Keeps the log matching a timer tagged as cardio: added once it stops,
    /// updated if its tag changes, and taken out when it's untagged. Safe to
    /// repeat, since the entry shares the timer's id.
    func sync(_ timer: QuickTimer) {
        let existing = log.entries.first { $0.id == timer.id }
        guard var entry = timer.cardioEntry else {
            if existing != nil { removeEntry(id: timer.id) }
            return
        }
        if let existing, existing.activity == entry.activity, existing.minutes == entry.minutes { return }
        log.remove(id: timer.id)
        // Minutes are the only number a timer has, so a goal in miles or laps isn't judged by it.
        if let activity = CardioActivity.named(entry.activity), activity.measure == .minutes {
            entry.goal = log.goal(for: activity)?.target
        }
        log.add(entry)
        save()
    }

    func removeEntry(id: UUID) {
        log.remove(id: id)
        save()
    }

    private func save() {
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(log) else { return }
        defaults.set(data, forKey: Self.logKey)
    }

    /// Minutes for each kind of cardio this week (Monday to Sunday).
    func thisWeek(now: Date = Date()) -> [CardioKind: Int] {
        CardioWeek.minutes(in: log, weekOf: now)
    }

    /// Minutes for each kind in one week of the triathlon plan.
    func minutes(inWeekStarting start: Date) -> [CardioKind: Int] {
        CardioWeek.minutes(in: log, from: start, to: start.addingTimeInterval(7 * 86_400))
    }

    private nonisolated static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func saveValue<T: Encodable>(_ value: T, forKey key: String) {
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private func savePlans() {
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(customPlans) else { return }
        defaults.set(data, forKey: Self.plansKey)
    }
}
