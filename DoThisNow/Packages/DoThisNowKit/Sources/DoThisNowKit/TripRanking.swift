import Foundation

// "Rank your picks" (app only, added 2026-12-14 from App HQ): when the flexible
// stops don't all fit in the time there is, everyone on the trip puts them in
// their own order, the orders are added up into one group order, and the
// winners are fitted around the fixed stops until time runs out.

/// One person's order of the flexible stops, first choice first.
public struct PersonRanking: Codable, Equatable, Sendable {
    public var name: String
    /// Stop ids, first choice first.
    public var order: [String]
    public var at: Date

    public init(name: String, order: [String], at: Date = Date()) {
        self.name = name
        self.order = order
        self.at = at
    }

    private enum CodingKeys: String, CodingKey {
        case name, order, at
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        order = try c.decodeIfPresent([String].self, forKey: .order) ?? []
        at = try c.decodeIfPresent(Date.self, forKey: .at) ?? Date(timeIntervalSince1970: 0)
    }
}

/// A flexible stop's place in the group's order, and whether it made the day.
public struct RankedPick: Equatable, Sendable {
    public var stop: TripStop
    /// 1 is the group's favorite.
    public var place: Int
    /// Everyone's positions added up (1 for a first choice). Lowest wins.
    public var points: Int
    /// How many people put it first.
    public var firstChoices: Int
    /// How many people put it in the top half of their list.
    public var rankedHigh: Int
    /// Tied on points with another stop, so the shorter one went first.
    public var tied: Bool
    public var included: Bool
    /// One plain line on why it made it in or didn't.
    public var reason: String
}

public struct RankResult: Equatable, Sendable {
    /// Every flexible stop, the group's favorite first.
    public var picks: [RankedPick]
    /// How many people's lists were counted.
    public var people: Int
    /// The stops that change when the result is used: winners on the day in
    /// order, the rest on the wish list.
    public var changes: [TripStop]

    public var included: [RankedPick] { picks.filter(\.included) }
    public var left: [RankedPick] { picks.filter { !$0.included } }
}

public enum TripRanking {
    /// The stops people rank: every flexible stop not done yet, on the day or the wish list.
    public static func candidates(_ planner: TripPlanner) -> [TripStop] {
        planner.dayStops.filter { !$0.isFixed && !$0.done } + planner.wishList.filter { !$0.isFixed && !$0.done }
    }

    /// True when every flexible stop would fit on the day without making anyone late
    /// or running past the end time. The ranking step only shows when this is false.
    public static func allFit(_ planner: TripPlanner) -> Bool {
        let picks = candidates(planner)
        guard picks.count >= 2 else { return true }
        let everything = planner.dayStops + planner.wishList.filter { !$0.isFixed && !$0.done }.map(onDay)
        let schedule = trial(planner, day: TripPlanner.sortingFixed(everything))
        return schedule.warnings.isEmpty && schedule.overEnd == 0
    }

    /// A person's list cleaned up: stops that are gone are dropped, and stops they
    /// haven't ranked yet go at the end in the order given.
    public static func normalized(_ order: [String], candidates: [TripStop]) -> [String] {
        let ids = candidates.map(\.id)
        var seen = Set<String>()
        var result: [String] = []
        for id in order where ids.contains(id) && !seen.contains(id) {
            result.append(id)
            seen.insert(id)
        }
        for id in ids where !seen.contains(id) {
            result.append(id)
        }
        return result
    }

    /// Adds up everyone's order (lowest total wins; a tie goes to the stop that
    /// takes less time), then fits the winners around the fixed stops, best
    /// position first, until nothing else fits.
    public static func combine(_ planner: TripPlanner, rankings: [PersonRanking]) -> RankResult {
        let picks = candidates(planner)
        let lists = rankings.map { normalized($0.order, candidates: picks) }
        let half = max(1, (picks.count + 1) / 2)

        struct Score {
            var stop: TripStop
            var points = 0
            var firsts = 0
            var high = 0
            var index: Int
        }
        var scores = picks.enumerated().map { Score(stop: $1, index: $0) }
        for list in lists {
            for (position, id) in list.enumerated() {
                guard let i = scores.firstIndex(where: { $0.stop.id == id }) else { continue }
                scores[i].points += position + 1
                if position == 0 { scores[i].firsts += 1 }
                if position < half { scores[i].high += 1 }
            }
        }
        let ordered = scores.sorted { a, b in
            if a.points != b.points { return a.points < b.points }
            if a.stop.stayMinutes != b.stop.stayMinutes { return a.stop.stayMinutes < b.stop.stayMinutes }
            if a.firsts != b.firsts { return a.firsts > b.firsts }
            return a.index < b.index
        }

        // Fit them in, the group's favorite first.
        var day = planner.dayStops.filter { $0.isFixed || $0.done }
        let base = trial(planner, day: day)
        var included = Set<String>()
        for score in ordered {
            var best: (day: [TripStop], schedule: TripSchedule)?
            for position in 0...day.count {
                var attempt = day
                attempt.insert(onDay(score.stop), at: position)
                attempt = TripPlanner.sortingFixed(attempt)
                let schedule = trial(planner, day: attempt)
                guard schedule.warnings.count <= base.warnings.count, schedule.overEnd <= base.overEnd else { continue }
                if let current = best, current.schedule.finish <= schedule.finish { continue }
                best = (attempt, schedule)
            }
            if let best {
                day = best.day
                included.insert(score.stop.id)
            }
        }

        let people = lists.count
        var result: [RankedPick] = []
        for (index, score) in ordered.enumerated() {
            let tied = ordered.contains { $0.stop.id != score.stop.id && $0.points == score.points } && people > 0
            let isIn = included.contains(score.stop.id)
            result.append(RankedPick(stop: score.stop, place: index + 1, points: score.points, firstChoices: score.firsts,
                                     rankedHigh: score.high, tied: tied, included: isIn,
                                     reason: reason(place: index + 1, firsts: score.firsts, high: score.high, people: people,
                                                    tied: tied, included: isIn)))
        }

        // What changes: the day in its new order, everything else on the wish list.
        var changes = TripPlanner.renumbered(day)
        let lastWish = planner.wishList.map(\.order).max() ?? 0
        var next = lastWish
        for pick in result where !pick.included {
            var stop = pick.stop
            if stop.onDay {
                next += 1
                stop.onDay = false
                stop.order = next
            }
            changes.append(stop)
        }
        return RankResult(picks: result, people: people, changes: changes)
    }

    static func reason(place: Int, firsts: Int, high: Int, people: Int, tied: Bool, included: Bool) -> String {
        var line: String
        if people == 0 {
            line = "No one has ranked yet"
        } else if firsts > 0 {
            line = "First choice for \(firsts) of \(people) \(people == 1 ? "person" : "people")"
        } else if high > 0 {
            line = "Ranked high by \(high) of \(people) \(people == 1 ? "person" : "people")"
        } else {
            line = "Ranked low by everyone"
        }
        if tied { line += " · tied, so the shorter stop went first" }
        if !included { line += " · didn’t fit in the time left" }
        return line
    }

    // MARK: Helpers

    private static func onDay(_ stop: TripStop) -> TripStop {
        var stop = stop
        stop.onDay = true
        return stop
    }

    /// The schedule if the day were exactly these stops, in this order.
    private static func trial(_ planner: TripPlanner, day: [TripStop]) -> TripSchedule {
        var copy = planner
        let ids = Set(day.map(\.id))
        let ordered = TripPlanner.renumbered(day)
        copy.stops = ordered + planner.stops.filter { !ids.contains($0.id) }.map { stop in
            var stop = stop
            stop.onDay = false
            return stop
        }
        return copy.schedule()
    }

    /// Keeps the newer list for each person, so two phones ranking at once both count.
    public static func merged(_ a: [String: PersonRanking], _ b: [String: PersonRanking]) -> [String: PersonRanking] {
        var result = a
        for (person, ranking) in b {
            if let mine = result[person], mine.at >= ranking.at { continue }
            result[person] = ranking
        }
        return result
    }
}
