import Foundation
import Observation
import OMMKit

/// Cardio history (for the "Try a little more" goals) and saved interval
/// timers. Both are saved apart from the program, under `cardioLog.v1` and
/// `intervalPlans.v1`, so Reset Program keeps them.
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
    /// The interval editor: a new timer, or a saved one to change.
    var editingPlan: IntervalPlan?

    @ObservationIgnored private let defaults: UserDefaults
    private nonisolated static let logKey = "cardioLog.v1"
    private nonisolated static let plansKey = "intervalPlans.v1"

    init(defaults: UserDefaults = .standard) {
        if Screenshots.isActive {
            self.defaults = UserDefaults(suiteName: "screenshots") ?? defaults
            log = Screenshots.sampleCardioLog()
            customPlans = [IntervalPlan(name: "Tabata", hard: 20, easy: 10, rounds: 8)]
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

    private func save() {
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(log) else { return }
        defaults.set(data, forKey: Self.logKey)
    }

    private func savePlans() {
        guard !Screenshots.isActive, let data = try? JSONEncoder().encode(customPlans) else { return }
        defaults.set(data, forKey: Self.plansKey)
    }
}
