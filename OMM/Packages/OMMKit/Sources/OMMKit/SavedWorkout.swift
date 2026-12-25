import Foundation

/// A workout in progress, saved after every step (`workout.v1`) so it can be
/// picked up again if iOS closes the app. Paced workouts spend hours resting,
/// so that happens. The rest is saved as its end time, never as ticks.
public struct SavedWorkout: Codable, Equatable, Sendable {
    /// A rest that was running.
    public struct Rest: Codable, Equatable, Sendable {
        public var endsAt: Date
        public var total: Int
        /// The rest before any +/- change, and whether it was paced.
        public var base: Int
        public var paced: Bool

        public init(endsAt: Date, total: Int, base: Int, paced: Bool) {
            self.endsAt = endsAt
            self.total = total
            self.base = base
            self.paced = paced
        }
    }

    /// An unfinished workout is offered for a day.
    public static let unfinishedLife: TimeInterval = 24 * 3600
    /// One that only needs its weights is offered for a week.
    public static let unloggedLife: TimeInterval = 7 * 24 * 3600

    public var groupKeys: [String]
    public var durationMinutes: Int
    /// The set on screen.
    public var index: Int
    /// The sets are done and counted; only the weight sheet is left.
    public var isFinished: Bool
    public var rest: Rest?
    public var restAdjustment: Int
    public var usePacedRest: Bool
    public var pacingEnd: Date?
    public var pacingMinRestMinutes: Int?
    public var plannedWeights: [String: String]
    public var chosenExercises: [String: String]
    public var loggedReps: [String: [String]]
    public var savedAt: Date

    public init(groupKeys: [String], durationMinutes: Int, index: Int, isFinished: Bool = false, rest: Rest? = nil,
                restAdjustment: Int = 0, usePacedRest: Bool = true, pacingEnd: Date? = nil,
                pacingMinRestMinutes: Int? = nil, plannedWeights: [String: String] = [:],
                chosenExercises: [String: String] = [:], loggedReps: [String: [String]] = [:], savedAt: Date) {
        self.groupKeys = groupKeys
        self.durationMinutes = durationMinutes
        self.index = index
        self.isFinished = isFinished
        self.rest = rest
        self.restAdjustment = restAdjustment
        self.usePacedRest = usePacedRest
        self.pacingEnd = pacingEnd
        self.pacingMinRestMinutes = pacingMinRestMinutes
        self.plannedWeights = plannedWeights
        self.chosenExercises = chosenExercises
        self.loggedReps = loggedReps
        self.savedAt = savedAt
    }

    public var plan: WorkoutPlan {
        WorkoutPlan(groupKeys: groupKeys, durationMinutes: durationMinutes)
    }

    /// Whether it still makes sense to offer it: groups this version knows, a
    /// real set, and not too old.
    public func canResume(now: Date) -> Bool {
        guard !groupKeys.isEmpty, groupKeys.allSatisfy({ Catalog.group($0) != nil }),
              plan.steps.indices.contains(index),
              loggedReps.values.allSatisfy({ $0.count == WorkoutPlan.setsPerGroup }) else { return false }
        return now.timeIntervalSince(savedAt) < (isFinished ? Self.unloggedLife : Self.unfinishedLife)
    }
}
