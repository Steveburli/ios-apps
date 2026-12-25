import Foundation

/// The screens of one workout: three rounds of upper → lower → core.
public struct WorkoutPlan: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        public let groupKey: String
        /// 1-based round number ("Set 2 of 3").
        public let set: Int

        public init(groupKey: String, set: Int) {
            self.groupKey = groupKey
            self.set = set
        }
    }

    public static let setsPerGroup = 3
    public static let durationRange: ClosedRange<Int> = 9...90
    public static let durationStep = 3
    /// For a new install: three supersets with a rest of 3:45 between them.
    public static let defaultDuration = 12
    /// What installs from before the rest moved (2026-12-24) keep if they never touched the slider.
    public static let earlierDefaultDuration = 27
    /// Time allowed for doing one set, before its rest.
    public static let secondsPerSet = 30

    /// The chosen groups in upper, lower, core order.
    public let groupKeys: [String]
    public let steps: [Step]
    /// Rest after each full superset (Steve, 2026-12-14: the sets in a superset
    /// run back to back). The time left after 30 seconds a set, split across the
    /// two rests between the three supersets. 12 minutes over 9 sets is 3:45.
    public let restSeconds: Int
    /// The length it was made for.
    public let durationMinutes: Int
    /// Cardio at the end. It comes out of the total, so the workout still fits.
    public let cardioMinutes: Int

    public init(groupKeys: [String], durationMinutes: Int, cardioMinutes: Int = 0) {
        let cardioMinutes = max(0, min(cardioMinutes, durationMinutes))
        let setMinutes = durationMinutes - cardioMinutes
        var steps: [Step] = []
        for set in 1...Self.setsPerGroup {
            for key in groupKeys {
                steps.append(Step(groupKey: key, set: set))
            }
        }
        self.groupKeys = groupKeys
        self.steps = steps
        self.durationMinutes = durationMinutes
        self.cardioMinutes = cardioMinutes
        if steps.isEmpty {
            restSeconds = 0
        } else {
            let free = Double(setMinutes * 60 - steps.count * Self.secondsPerSet)
            restSeconds = max(0, Int((free / Double(Self.setsPerGroup - 1)).rounded()))
        }
    }

    /// Sets still to come after the one at `index`.
    public func setsAfter(_ index: Int) -> Int {
        max(0, steps.count - 1 - index)
    }

    /// Whether the set at `index` ends a superset, so a rest can follow it.
    public func endsSuperset(_ index: Int) -> Bool {
        !groupKeys.isEmpty && (index + 1) % groupKeys.count == 0
    }

    /// Rests still to come from the set at `index` on: one after each superset but the last.
    public func restsAfter(_ index: Int) -> Int {
        guard steps.indices.contains(index) else { return 0 }
        return Self.setsPerGroup - steps[index].set
    }

    /// Sets from the one at `index` to the end of its superset, counting both.
    public func setsToSupersetEnd(_ index: Int) -> Int {
        guard !groupKeys.isEmpty else { return 0 }
        return groupKeys.count - index % groupKeys.count
    }

    /// Body areas worked, in workout order, for the stretches afterwards.
    public var areas: [String] {
        var seen = Set<String>()
        return groupKeys.compactMap { Catalog.group($0)?.area }.filter { seen.insert($0).inserted }
    }
}

/// The home grid's picks: at most one group per category.
public struct GroupSelection: Equatable, Sendable {
    private var picks: [MuscleCategory: String] = [:]

    public init() {}

    public subscript(category: MuscleCategory) -> String? {
        picks[category]
    }

    public func contains(_ group: MuscleGroup) -> Bool {
        picks[group.category] == group.key
    }

    /// Picks the group, replacing any other in its category, or unpicks it.
    public mutating func toggle(_ group: MuscleGroup) {
        picks[group.category] = contains(group) ? nil : group.key
    }

    /// Picked keys in upper, lower, core order.
    public var orderedKeys: [String] {
        MuscleCategory.allCases.compactMap { picks[$0] }
    }

    public var isEmpty: Bool {
        picks.isEmpty
    }

    public mutating func clear() {
        picks.removeAll()
    }

    /// Drops picks that have since been finished.
    public mutating func removeCompleted(in state: ProgramState) {
        for (category, key) in picks {
            if let group = Catalog.group(key), state.isDone(group) {
                picks[category] = nil
            }
        }
    }
}
