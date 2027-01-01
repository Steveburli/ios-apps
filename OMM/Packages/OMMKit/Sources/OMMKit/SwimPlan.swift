import Foundation

/// One part of a planned swim: how long it lasts and what the voice says as it starts.
public struct SwimPart: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var line: String
    public var seconds: Int

    public init(id: UUID = UUID(), line: String, seconds: Int) {
        self.id = id
        self.line = line
        self.seconds = seconds
    }
}

/// What a swim is for. Each one lays out its parts ahead of time.
public enum SwimGoal: String, CaseIterable, Identifiable, Sendable {
    case steady = "Steady"
    case intervals = "Intervals"
    case distance = "Distance"
    public var id: Self { self }
}

/// A whole swim planned on dry land (App HQ, 2026-12-31). Nothing can be pressed
/// in the pool, so every call is worked out before the start. It goes by time
/// alone: the phone can't count laps. Saved under `swimPlans.v1`.
public struct SwimPlan: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var parts: [SwimPart]
    /// Minutes between "20 minutes left" calls. 0 turns them off; "Halfway" always plays.
    public var checkInMinutes: Int

    public init(id: UUID = UUID(), name: String, parts: [SwimPart], checkInMinutes: Int = 5) {
        self.id = id
        self.name = name
        self.parts = parts
        self.checkInMinutes = checkInMinutes
    }

    public static let minutesRange: ClosedRange<Int> = 5...120
    public static let lapsRange: ClosedRange<Int> = 4...200
    public static let secondsPerLapRange: ClosedRange<Int> = 20...180
    public static let checkInChoices = [0, 5, 10]
    public static let lengthChoices = [15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 420, 600, 900, 1200, 1500, 1800, 2400, 3000, 3600]
    /// Seconds to put the phone down and get in before the first call.
    public static let leadChoices = [10, 30, 60]

    /// Built in: 30 minutes at an even pace.
    public static let steady30 = SwimPlan(
        id: UUID(uuidString: "53574D00-0000-4000-8000-000000000030")!,
        name: "Steady 30 minutes", parts: steadyParts(minutes: 30))

    public static func newCustom() -> SwimPlan {
        SwimPlan(name: "My swim", parts: steadyParts(minutes: 30))
    }

    public var totalSeconds: Int { parts.reduce(0) { $0 + $1.seconds } }

    public var totalMinutes: Int { Int((Double(totalSeconds) / 60).rounded()) }

    /// "3 parts · 30 min"
    public var summary: String {
        "\(parts.count) \(parts.count == 1 ? "part" : "parts") · \(totalMinutes) min"
    }

    // MARK: Laying out a swim

    /// Warm-up, one long steady part and a cool-down, adding up to `minutes`.
    public static func steadyParts(minutes: Int) -> [SwimPart] {
        let edge = minutes < 10 ? 0 : max(1, minutes / 10)
        var parts: [SwimPart] = []
        if edge > 0 { parts.append(SwimPart(line: "Warm up, nice and easy", seconds: edge * 60)) }
        parts.append(SwimPart(line: "Steady laps", seconds: (minutes - 2 * edge) * 60))
        if edge > 0 { parts.append(SwimPart(line: "Cool down, easy laps", seconds: edge * 60)) }
        return parts
    }

    /// Warm-up, then 2 minutes hard and 1 minute at the wall for as long as they
    /// fit, then a cool-down with whatever time is left.
    public static func intervalParts(minutes: Int) -> [SwimPart] {
        let warmUp = minutes < 10 ? 1 : max(2, minutes / 10)
        let rounds = max(1, (minutes - warmUp - 1) / 3)
        var parts = [SwimPart(line: "Warm up, nice and easy", seconds: warmUp * 60)]
        for round in 1...rounds {
            parts.append(SwimPart(line: "Push hard, round \(round) of \(rounds)", seconds: 120))
            parts.append(SwimPart(line: "Rest at the wall", seconds: 60))
        }
        parts.append(SwimPart(line: "Cool down, easy laps", seconds: (minutes - warmUp - rounds * 3) * 60))
        return parts.filter { $0.seconds > 0 }
    }

    /// A number of laps, timed from how long one lap usually takes.
    public static func distanceParts(laps: Int, secondsPerLap: Int) -> [SwimPart] {
        let edge = laps < 8 ? 0 : min(4, laps / 8)
        func part(_ words: String, _ count: Int) -> SwimPart {
            SwimPart(line: "\(words) \(count) \(count == 1 ? "lap" : "laps")", seconds: count * secondsPerLap)
        }
        guard edge > 0 else { return [part("Steady", laps)] }
        return [part("Easy", edge), part("Steady", laps - 2 * edge), part("Cool down, easy", edge)]
    }

    // MARK: Following along

    public struct Position: Equatable, Sendable {
        public let index: Int
        public let start: Int
        public let end: Int
    }

    /// The part running `elapsed` seconds in, or nil once it's done.
    public func position(at elapsed: Int) -> Position? {
        var start = 0
        for (index, part) in parts.enumerated() {
            let end = start + part.seconds
            if elapsed < end { return Position(index: index, start: start, end: end) }
            start = end
        }
        return nil
    }

    // MARK: What the voice says

    /// Every call, in time order. Each part opens with a chime, its own line and
    /// its length, and has a 10-second warning. "Halfway, 12 minutes left" and
    /// the regular check-ins are worked in between and never talk over those.
    public func cues(lead: Int = 0) -> [IntervalCue] {
        var cues: [IntervalCue] = []
        if lead > 0 {
            cues.append(IntervalCue(at: -lead, text: "Starting in \(IntervalPlan.spokenLength(lead)).", sound: .voice))
            if lead >= 10 {
                for count in [3, 2, 1] { cues.append(IntervalCue(at: -count, text: "\(count)", sound: .voice)) }
            }
        }
        let total = totalSeconds
        var start = 0
        var busy: [Int] = []
        for (index, part) in parts.enumerated() {
            let end = start + part.seconds
            cues.append(IntervalCue(at: start, text: "\(Self.sentence(part.line)) \(IntervalPlan.spokenLength(part.seconds)).", sound: .change))
            busy.append(start)
            if part.seconds >= 20 {
                let next = index + 1 < parts.count ? "10 seconds. Next, \(Self.sentence(parts[index + 1].line, capital: false))" : "10 seconds to go."
                cues.append(IntervalCue(at: end - 10, text: next, sound: .voice))
                busy.append(end - 10)
            }
            start = end
        }
        busy.append(total)
        func isClear(_ second: Int) -> Bool { !busy.contains { abs($0 - second) < 8 } }

        if total >= 120 {
            var halfway = total / 2
            while halfway < total && !isClear(halfway) { halfway += 1 }
            if halfway < total {
                cues.append(IntervalCue(at: halfway, text: "Halfway, \(Self.left(total - halfway)) left.", sound: .voice))
                busy.append(halfway)
            }
            if checkInMinutes > 0 {
                for left in stride(from: checkInMinutes * 60, to: total, by: checkInMinutes * 60) {
                    let second = total - left
                    // Not right after the start, and not on top of Halfway.
                    guard second >= 60, abs(second - halfway) >= 60, isClear(second) else { continue }
                    cues.append(IntervalCue(at: second, text: "\(Self.left(left)) left.", sound: .voice))
                }
            }
        }
        cues.append(IntervalCue(at: total, text: "Time. That's your swim. Great work.", sound: .change))
        return cues.sorted { $0.at < $1.at }
    }

    /// Whole minutes when there are at least two left, otherwise to the second.
    private static func left(_ seconds: Int) -> String {
        seconds >= 120 ? IntervalPlan.spokenLength(Int((Double(seconds) / 60).rounded()) * 60) : IntervalPlan.spokenLength(seconds)
    }

    /// The line as typed, ending in a full stop, so the voice pauses after it.
    private static func sentence(_ line: String, capital: Bool = true) -> String {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { text = "Next part" }
        if !capital { text = text.prefix(1).lowercased() + text.dropFirst() }
        if let last = text.last, ".!?".contains(last) { return text }
        return text + "."
    }
}
