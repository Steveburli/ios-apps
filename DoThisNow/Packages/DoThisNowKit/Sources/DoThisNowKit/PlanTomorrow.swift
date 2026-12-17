import Foundation

/// Two tasks facing off in "Plan tomorrow": you tap the more important one.
public struct Matchup: Identifiable, Equatable, Sendable {
    public let a: TaskItem
    public let b: TaskItem

    public init(a: TaskItem, b: TaskItem) {
        self.a = a
        self.b = b
    }

    public var id: String { a.id + "|" + b.id }
}

/// A task piece placed in one of tomorrow's gaps.
public struct PuzzlePlacement: Equatable, Sendable {
    public let taskID: String
    public let start: Int
    public let minutes: Int

    public init(taskID: String, start: Int, minutes: Int) {
        self.taskID = taskID
        self.start = start
        self.minutes = minutes
    }
}

/// The bedtime planning game (app only): swipe cards, head-to-head
/// matchups for close calls, then a puzzle where tasks are pieces sized to
/// their length and tomorrow's gaps are the holes.
public enum PlanTomorrow {
    /// At most this many matchups, so bedtime planning stays quick.
    public static let matchupLimit = 5

    /// Close calls: tasks in the same tier, paired in order. Each task
    /// plays at most once.
    public static func matchups(_ tasks: [TaskItem], limit: Int = matchupLimit) -> [Matchup] {
        var result: [Matchup] = []
        for tier in Tier.all {
            let same = tasks.filter { $0.tier == tier }
            var index = 0
            while index + 1 < same.count, result.count < limit {
                result.append(Matchup(a: same[index], b: same[index + 1]))
                index += 2
            }
        }
        return result
    }

    /// The winner moves up a tier (Top priority stays put).
    public static func promote(_ tier: Int) -> Int {
        max(1, tier - 1)
    }

    /// Where a piece of `minutes` goes in a gap that already holds `used`
    /// minutes, or nil if it doesn't fit.
    public static func snap(minutes: Int, into gap: TimeSpan, used: Int) -> Int? {
        let start = Int(gap.start) + used
        return Double(start + minutes) <= gap.end ? start : nil
    }

    /// Fills the gaps in order with the pieces in order, first fit. Pieces
    /// that fit nowhere are returned as left over.
    public static func autoFit(_ pieces: [(id: String, minutes: Int)], gaps: [TimeSpan])
        -> (placed: [PuzzlePlacement], leftOver: [String]) {
        var used = Array(repeating: 0, count: gaps.count)
        var placed: [PuzzlePlacement] = []
        var leftOver: [String] = []
        for piece in pieces {
            var done = false
            for (index, gap) in gaps.enumerated() {
                if let start = snap(minutes: piece.minutes, into: gap, used: used[index]) {
                    placed.append(PuzzlePlacement(taskID: piece.id, start: start, minutes: piece.minutes))
                    used[index] += piece.minutes
                    done = true
                    break
                }
            }
            if !done { leftOver.append(piece.id) }
        }
        return (placed, leftOver)
    }
}

extension Engine {
    /// The free stretches on a day at least `minimum` minutes long, from
    /// wake-up (or now, today) to bedtime: the puzzle's holes.
    public func openGaps(on day: CalendarDay, minimum: Int = 15) -> [TimeSpan] {
        let plan = planDay(day)
        var busy = state.meetingSettings.on ? plan.locked : plan.rocks
        busy += plan.blocks.map { TimeSpan(start: Double($0.start), end: Double($0.end)) }
        busy += plan.live.map { TimeSpan(start: $0.coreStart, end: $0.leave + $0.travel) }
        busy += plan.doing.map { TimeSpan(start: $0.start, end: $0.end) }
        if let meal = plan.meal { busy.append(meal) }
        return DayPlanner.freeSlots(busy, from: plan.dayStart, to: plan.bed).compactMap { slot in
            let start = (slot.start / 5).rounded(.up) * 5
            guard slot.end - start >= Double(minimum) else { return nil }
            return TimeSpan(start: start, end: slot.end)
        }
    }
}
