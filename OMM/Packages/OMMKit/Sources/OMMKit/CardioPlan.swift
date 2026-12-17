import Foundation

/// The kinds of cardio the Cardio tab tracks goals for. Every logged activity
/// falls into one of them.
public enum CardioKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case run
    case bike
    case swim
    case hiit
    case sport
    case other

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .run: return "Run"
        case .bike: return "Bike"
        case .swim: return "Swim"
        case .hiit: return "HIIT and intervals"
        case .sport: return "Sports"
        case .other: return "Other cardio"
        }
    }

    public var systemImage: String {
        switch self {
        case .run: return "figure.run"
        case .bike: return "figure.outdoor.cycle"
        case .swim: return "figure.pool.swim"
        case .hiit: return "bolt.heart.fill"
        case .sport: return "sportscourt.fill"
        case .other: return "heart.fill"
        }
    }

    /// The kind a logged activity counts toward.
    public static func of(activity name: String) -> CardioKind {
        switch name {
        case "Outdoor Run", "Treadmill Walk or Jog": return .run
        case "Outdoor Bike Ride", "Stationary Bike": return .bike
        case "Swimming": return .swim
        case CardioActivity.intervals.name, CardioActivity.hiit.name, "High Knees", "Jump Rope (or the motion without a rope)":
            return .hiit
        case CardioActivity.sport.name: return .sport
        default: return .other
        }
    }
}

/// Weekly cardio targets in minutes, and the kinds you rotate through. Saved
/// under `cardioGoals.v1`.
public struct CardioGoals: Codable, Equatable, Sendable {
    /// Minutes a week, by `CardioKind.rawValue`. Missing means 0.
    public var targets: [String: Int]
    /// The kinds "Today's pick" chooses from, in your order.
    public var rotation: [CardioKind]

    public init(targets: [String: Int], rotation: [CardioKind]) {
        self.targets = targets
        self.rotation = rotation
    }

    /// The starting targets, from Peter Attia's guidance: about 3 hours a week of
    /// steady Zone 2 (split here across run, bike and swim) plus one hard
    /// interval session (about 30 minutes, like the Norwegian 4x4).
    public static let attia = CardioGoals(
        targets: [CardioKind.run.rawValue: 60, CardioKind.bike.rawValue: 60,
                  CardioKind.swim.rawValue: 60, CardioKind.hiit.rawValue: 30],
        rotation: [.run, .bike, .swim, .hiit])

    public static let note = """
        Peter Attia (in his book Outlive and on his podcast) suggests about 3 hours a week of steady \
        Zone 2 cardio, at a pace where you can still talk but only just, plus one hard interval session \
        a week, like the Norwegian 4x4. These starting targets split the 3 hours across run, bike and \
        swim and add 30 minutes of intervals. Change any number to suit you.
        """

    public static let minutesStep = 15
    public static let minutesRange: ClosedRange<Int> = 0...600

    public func target(for kind: CardioKind) -> Int {
        max(0, targets[kind.rawValue] ?? 0)
    }

    public mutating func setTarget(_ minutes: Int, for kind: CardioKind) {
        targets[kind.rawValue] = min(max(minutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
    }

    public var totalTarget: Int {
        CardioKind.allCases.reduce(0) { $0 + target(for: $1) }
    }
}

/// Weeks run Monday to Sunday.
public enum CardioWeek {
    public static func calendar(_ base: Calendar = .current) -> Calendar {
        var calendar = base
        calendar.firstWeekday = 2
        return calendar
    }

    /// Midnight on the Monday of the week holding `date`.
    public static func start(of date: Date, calendar base: Calendar = .current) -> Date {
        let calendar = calendar(base)
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Minutes logged for each kind between `start` (included) and `end` (not included).
    public static func minutes(in log: CardioLog, from start: Date, to end: Date) -> [CardioKind: Int] {
        var result: [CardioKind: Int] = [:]
        for entry in log.entries where entry.date >= start && entry.date < end {
            result[CardioKind.of(activity: entry.activity), default: 0] += max(0, entry.minutes)
        }
        return result
    }

    /// Minutes for each kind in the week holding `now`.
    public static func minutes(in log: CardioLog, weekOf now: Date, calendar: Calendar = .current) -> [CardioKind: Int] {
        let start = start(of: now, calendar: calendar)
        let end = CardioWeek.calendar(calendar).date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86_400)
        return minutes(in: log, from: start, to: end)
    }

    /// Today's pick: the kind in your rotation you're furthest behind on this
    /// week (by share of its target, or by minutes when it has none). Ties go
    /// to the earlier one in your rotation. Nil when the rotation is empty.
    public static func pick(goals: CardioGoals, done: [CardioKind: Int]) -> CardioKind? {
        var best: (kind: CardioKind, score: Double)?
        for kind in goals.rotation {
            let minutes = Double(done[kind] ?? 0)
            let target = Double(goals.target(for: kind))
            let score = target > 0 ? minutes / target : 1 + minutes / 1_000
            if best == nil || score < best!.score { best = (kind, score) }
        }
        return best?.kind
    }
}

// MARK: Triathlon planner

public enum TriDistance: String, Codable, CaseIterable, Sendable, Identifiable {
    case sprint
    case olympic
    case half
    case full

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .sprint: return "Sprint"
        case .olympic: return "Olympic"
        case .half: return "Half Ironman (70.3)"
        case .full: return "Full Ironman"
        }
    }

    public var detail: String {
        switch self {
        case .sprint: return "750 m swim, 20 km bike, 5 km run"
        case .olympic: return "1.5 km swim, 40 km bike, 10 km run"
        case .half: return "1.9 km swim, 90 km bike, 21.1 km run"
        case .full: return "3.8 km swim, 180 km bike, 42.2 km run"
        }
    }

    /// The usual length of a plan, in weeks, race week included.
    public var planWeeks: Int {
        switch self {
        case .sprint: return 8
        case .olympic: return 12
        case .half: return 16
        case .full: return 20
        }
    }

    /// Easier weeks before race week.
    public var taperWeeks: Int {
        switch self {
        case .sprint, .olympic: return 1
        case .half, .full: return 2
        }
    }

    /// Minutes in the biggest week: swim, bike, run.
    public var peak: (swim: Int, bike: Int, run: Int) {
        switch self {
        case .sprint: return (90, 150, 120)
        case .olympic: return (120, 210, 165)
        case .half: return (150, 330, 240)
        case .full: return (210, 480, 300)
        }
    }
}

/// The race you're training for. Saved under `triRace.v1`.
public struct TriRace: Codable, Equatable, Sendable {
    public var date: Date
    public var distance: TriDistance

    public init(date: Date, distance: TriDistance) {
        self.date = date
        self.distance = distance
    }
}

public struct TriWeek: Equatable, Sendable, Identifiable {
    public enum Phase: String, Sendable {
        case base = "Base"
        case build = "Build"
        case peak = "Peak"
        case easy = "Easy week"
        case taper = "Taper"
        case race = "Race week"
    }

    /// 1 is the first week of the plan.
    public let number: Int
    /// Midnight on the week's Monday.
    public let start: Date
    public let phase: Phase
    public let swim: Int
    public let bike: Int
    public let run: Int

    public var id: Int { number }
    public var total: Int { swim + bike + run }
}

/// Builds a week-by-week triathlon plan. The rules follow the common shape of
/// well-known training guides (for example Joe Friel's The Triathlete's
/// Training Bible): start at about 55% of the biggest week, build steadily,
/// ease off every fourth week (about 30% less), peak a week or two before the
/// race, taper (about 60%), then a light race week (about 40%).
public enum TriPlanner {
    public static let startShare = 0.55
    public static let easyShare = 0.7
    public static let taperShare = 0.6
    public static let raceShare = 0.4

    public static let rules = [
        "The plan starts at about 55% of its biggest week and builds steadily from there.",
        "Every fourth week is an easy week, about 30% lighter, so your body can catch up.",
        "The biggest week comes just before the taper.",
        "Taper: \(Int(taperShare * 100))% of the biggest week (1 week for Sprint and Olympic, 2 for longer races).",
        "Race week is light, about \(Int(raceShare * 100))%, with short, easy sessions.",
        "If the race is further away than the usual plan length, the extra weeks at the start hold at the starting level.",
    ]

    /// Every week from the one holding `now` to race week. Empty if the race is in the past.
    public static func weeks(for race: TriRace, from now: Date, calendar base: Calendar = .current) -> [TriWeek] {
        let calendar = CardioWeek.calendar(base)
        let first = CardioWeek.start(of: now, calendar: base)
        let raceWeek = CardioWeek.start(of: race.date, calendar: base)
        guard raceWeek >= first else { return [] }
        let days = calendar.dateComponents([.day], from: first, to: raceWeek).day ?? 0
        let count = Int((Double(days) / 7).rounded()) + 1
        let taper = min(race.distance.taperWeeks, max(0, count - 1))
        let buildCount = count - 1 - taper
        let hold = max(0, buildCount - (race.distance.planWeeks - 1 - race.distance.taperWeeks))
        let ramp = buildCount - hold
        let peak = race.distance.peak

        var result: [TriWeek] = []
        for index in 0..<count {
            var share = 0.0
            var phase = TriWeek.Phase.base
            if index == count - 1 {
                (share, phase) = (raceShare, .race)
            } else if index >= buildCount {
                (share, phase) = (taperShare, .taper)
            } else if index < hold {
                (share, phase) = (startShare, .base)
            } else {
                let step = index - hold
                let progress = ramp > 1 ? Double(step) / Double(ramp - 1) : 1
                let ramped = startShare + (1 - startShare) * progress
                if (step + 1) % 4 == 0 && step != ramp - 1 {
                    (share, phase) = (ramped * easyShare, .easy)
                } else if step == ramp - 1 {
                    (share, phase) = (ramped, .peak)
                } else {
                    (share, phase) = (ramped, step < ramp / 2 ? .base : .build)
                }
            }
            let start = calendar.date(byAdding: .weekOfYear, value: index, to: first) ?? first
            result.append(TriWeek(number: index + 1, start: start, phase: phase,
                                  swim: roundFive(Double(peak.swim) * share),
                                  bike: roundFive(Double(peak.bike) * share),
                                  run: roundFive(Double(peak.run) * share)))
        }
        return result
    }

    private static func roundFive(_ minutes: Double) -> Int {
        Int((minutes / 5).rounded()) * 5
    }
}
