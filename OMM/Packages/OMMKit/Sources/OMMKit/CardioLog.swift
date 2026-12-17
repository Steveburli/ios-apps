import Foundation

/// The one number, besides minutes, that each kind of cardio is measured by.
public enum CardioMeasure: String, Codable, Sendable {
    case miles
    case laps
    case level
    case floors
    /// Minutes are the only number (the no-equipment moves and interval timers).
    case minutes

    /// "mi", "laps", ...
    public var unit: String {
        switch self {
        case .miles: return "mi"
        case .laps: return "laps"
        case .level: return "level"
        case .floors: return "floors"
        case .minutes: return "min"
        }
    }

    /// The field's name in the log card.
    public var question: String {
        switch self {
        case .miles: return "Miles"
        case .laps: return "Laps"
        case .level: return "Level"
        case .floors: return "Floors"
        case .minutes: return "Minutes"
        }
    }

    public var allowsDecimals: Bool {
        self == .miles
    }

    /// The smallest step up: 0.1 mile, 1 lap, 1 level, 1 floor or 1 minute.
    public var minimumStep: Double {
        self == .miles ? 0.1 : 1
    }

    /// Rounds to what this measure is counted in.
    public func rounded(_ value: Double) -> Double {
        allowsDecimals ? (value * 10).rounded() / 10 : value.rounded()
    }

    /// "1.5 mi", "20 laps", "level 8", "12 min"
    public func format(_ value: Double) -> String {
        let number = allowsDecimals ? String(format: "%.1f", value) : String(Int(value.rounded()))
        switch self {
        case .level: return "level \(number)"
        case .minutes: return "\(number) min"
        default: return "\(number) \(unit)"
        }
    }
}

/// Every kind of cardio OMM knows, with how it is measured.
public struct CardioActivity: Equatable, Hashable, Sendable, Identifiable {
    public let name: String
    public let measure: CardioMeasure
    /// Short name for the "Going up" line, like "swim".
    public let shortName: String

    public var id: String { name }

    public init(name: String, measure: CardioMeasure, shortName: String) {
        self.name = name
        self.measure = measure
        self.shortName = shortName
    }

    /// Done on its own, outside an OMM workout: swims, runs and rides.
    public static let outdoor: [CardioActivity] = [
        CardioActivity(name: "Swimming", measure: .laps, shortName: "swim"),
        CardioActivity(name: "Outdoor Run", measure: .miles, shortName: "run"),
        CardioActivity(name: "Outdoor Bike Ride", measure: .miles, shortName: "ride"),
    ]

    public static let gym: [CardioActivity] = [
        CardioActivity(name: "Treadmill Walk or Jog", measure: .miles, shortName: "treadmill"),
        CardioActivity(name: "Stationary Bike", measure: .miles, shortName: "bike"),
        CardioActivity(name: "Rowing Machine", measure: .level, shortName: "rower"),
        CardioActivity(name: "Elliptical", measure: .level, shortName: "elliptical"),
        CardioActivity(name: "Stair Climber", measure: .floors, shortName: "stairs"),
    ]

    public static let noEquipment: [CardioActivity] = Cardio.noEquipment.map {
        CardioActivity(name: $0, measure: .minutes, shortName: CardioActivity.makeShortName(for: $0))
    }

    public static let intervals = CardioActivity(name: "Interval Timer", measure: .minutes, shortName: "intervals")

    /// A hard interval workout of your own, and any sport. Both are logged in minutes.
    public static let hiit = CardioActivity(name: "HIIT Workout", measure: .minutes, shortName: "HIIT")
    public static let sport = CardioActivity(name: "Sports (pickleball, basketball…)", measure: .minutes, shortName: "sports")
    public static let more: [CardioActivity] = [hiit, sport]

    public static let all: [CardioActivity] = outdoor + gym + noEquipment + more + [intervals]

    public static func named(_ name: String) -> CardioActivity? {
        all.first { $0.name == name }
    }

    /// "Brisk Walk (outside ...)" → "brisk walk"
    private static func makeShortName(for name: String) -> String {
        let base = name.split(separator: "(").first.map(String.init) ?? name
        return base.trimmingCharacters(in: .whitespaces).lowercased()
    }
}

/// One cardio session: what, when, how long, the activity's number (if
/// typed) and the goal that was shown for it.
public struct CardioEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var activity: String
    public var date: Date
    public var minutes: Int
    /// Miles, laps, level or floors. Nil when left blank (or for minutes-only activities).
    public var amount: Double?
    /// The "try a little more" goal shown before this session, in the same measure.
    public var goal: Double?

    public init(id: UUID = UUID(), activity: String, date: Date, minutes: Int, amount: Double? = nil, goal: Double? = nil) {
        self.id = id
        self.activity = activity
        self.date = date
        self.minutes = minutes
        self.amount = amount
        self.goal = goal
    }

    /// The number the goal is about: the amount, or minutes for minutes-only activities.
    public func value(for measure: CardioMeasure) -> Double? {
        measure == .minutes ? Double(minutes) : amount
    }
}

/// "Try a little more": last time's number and a small goal for next time.
public struct CardioGoal: Equatable, Sendable {
    public let measure: CardioMeasure
    public let last: Double
    public let target: Double
    /// True when last time met its goal (or had none), so the target went up.
    public let raised: Bool

    /// "1.5 mi last time, try 1.6"
    public var text: String {
        let lastText = measure.format(last)
        guard raised else { return "\(lastText) last time. Try \(measure.format(target)) again" }
        let targetNumber = measure.allowsDecimals ? String(format: "%.1f", target) : String(Int(target.rounded()))
        return "\(lastText) last time, try \(targetNumber)"
    }
}

/// The saved cardio history, newest last.
public struct CardioLog: Codable, Equatable, Sendable {
    public var entries: [CardioEntry]

    public init(entries: [CardioEntry] = []) {
        self.entries = entries
    }

    public mutating func add(_ entry: CardioEntry) {
        entries.append(entry)
        entries.sort { $0.date < $1.date }
    }

    public mutating func remove(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    /// Past sessions of one activity, newest last.
    public func history(for activity: String) -> [CardioEntry] {
        entries.filter { $0.activity == activity }
    }

    /// Next session's goal for an activity, from its last session with a number.
    /// The rule: about 5% more (at least 0.1 mile, 1 lap, 1 level, 1 floor or
    /// 1 minute) when last time hit its goal or had none; the same goal again
    /// when it didn't, so it never goes up twice in a row without a hit.
    public func goal(for activity: CardioActivity) -> CardioGoal? {
        let measure = activity.measure
        guard let last = history(for: activity.name).last(where: { $0.value(for: measure) != nil }),
              let value = last.value(for: measure), value > 0 else { return nil }
        if let goal = last.goal, value < goal {
            return CardioGoal(measure: measure, last: value, target: goal, raised: false)
        }
        return CardioGoal(measure: measure, last: value, target: Self.nextTarget(after: value, measure: measure), raised: true)
    }

    public static func nextTarget(after value: Double, measure: CardioMeasure) -> Double {
        let step = max(measure.minimumStep, measure.rounded(value * 0.05))
        return measure.rounded(value + step)
    }

    /// Cardio wins in the 7 days up to `now`: sessions that beat the previous
    /// session of the same activity. Newest first, one per activity.
    public func wins(now: Date) -> [ProgressWin] {
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var seen = Set<String>()
        var result: [ProgressWin] = []
        for (index, entry) in entries.enumerated().reversed() where entry.date >= weekAgo && entry.date <= now {
            guard !seen.contains(entry.activity), let activity = CardioActivity.named(entry.activity) else { continue }
            let measure = activity.measure
            guard let value = entry.value(for: measure),
                  let previous = entries[..<index].last(where: { $0.activity == entry.activity && $0.value(for: measure) != nil }),
                  let before = previous.value(for: measure), value > before else { continue }
            seen.insert(entry.activity)
            let gain = measure.rounded(value - before)
            let gainText = measure.allowsDecimals ? String(format: "%.1f", gain) : String(Int(gain.rounded()))
            let unit: String
            if measure == .level {
                unit = gain == 1 ? " level" : " levels"
            } else {
                unit = " " + measure.unit
            }
            result.append(ProgressWin(date: entry.date, text: "\(activity.shortName) +\(gainText)\(unit)"))
        }
        return result
    }
}

/// A small step up, for the "Going up" line on the home screen.
public struct ProgressWin: Codable, Equatable, Sendable {
    public var date: Date
    /// "bench +5 lb", "swim +2 laps"
    public var text: String

    public init(date: Date, text: String) {
        self.date = date
        self.text = text
    }
}

/// Lift wins: a saved weight higher than the one before. Kept apart from the
/// program (`liftWins.v1`).
public enum GoingUp {
    /// The win for one weight key ("Group|Exercise"), if the new weight is higher.
    public static func liftWin(key: String, old: String?, new: String, date: Date) -> ProgressWin? {
        guard let oldValue = old.flatMap(Double.init), let newValue = Double(new), newValue > oldValue else { return nil }
        let exercise = key.split(separator: "|").dropFirst().first.map(String.init) ?? key
        let name = (exercise.split(separator: "(").first.map(String.init) ?? exercise)
            .trimmingCharacters(in: .whitespaces)
        let gain = newValue - oldValue
        let gainText = gain == gain.rounded() ? String(Int(gain)) : String(format: "%.1f", gain)
        return ProgressWin(date: date, text: "\(name) +\(gainText) lb")
    }

    /// "Going up: Bench Press +5 lb, swim +2 laps this week", from the newest
    /// wins in the last 7 days, at most `limit`. Nil when there are none.
    public static func line(lifts: [ProgressWin], cardio: [ProgressWin], now: Date, limit: Int = 3) -> String? {
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        let recent = (lifts + cardio)
            .filter { $0.date >= weekAgo && $0.date <= now }
            .sorted { $0.date > $1.date }
        guard !recent.isEmpty else { return nil }
        return recent.prefix(limit).map(\.text).joined(separator: ", ") + " this week"
    }
}
