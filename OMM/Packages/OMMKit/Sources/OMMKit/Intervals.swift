import Foundation

/// An interval timer for the cardio block, like the Norwegian 4x4: hard and
/// easy stretches of different lengths, repeated in rounds, with an optional
/// warm-up and cool-down. Saved timers are kept apart from the program
/// (`intervalPlans.v1`), so Reset Program keeps them.
public struct IntervalPlan: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// All lengths are in seconds.
    public var warmUp: Int
    public var hard: Int
    public var easy: Int
    public var rounds: Int
    public var coolDown: Int
    /// What the voice calls each part, like "Run hard" and "Jog".
    public var hardLabel: String
    public var easyLabel: String

    public init(id: UUID = UUID(), name: String, warmUp: Int = 0, hard: Int, easy: Int, rounds: Int,
                coolDown: Int = 0, hardLabel: String = "Hard", easyLabel: String = "Easy") {
        self.id = id
        self.name = name
        self.warmUp = warmUp
        self.hard = hard
        self.easy = easy
        self.rounds = rounds
        self.coolDown = coolDown
        self.hardLabel = hardLabel
        self.easyLabel = easyLabel
    }

    /// 4 minutes hard, 3 minutes easy, 4 times.
    public static let norwegian4x4 = IntervalPlan(
        id: UUID(uuidString: "4A4A4A4A-0000-4000-8000-000000000044")!,
        name: "Norwegian 4x4", hard: 240, easy: 180, rounds: 4,
        hardLabel: "Run hard", easyLabel: "Jog")

    /// A fresh custom timer for the editor to start from.
    public static func newCustom() -> IntervalPlan {
        IntervalPlan(name: "My intervals", warmUp: 0, hard: 60, easy: 60, rounds: 8)
    }

    public static let roundsRange: ClosedRange<Int> = 1...20
    /// The editor's choices for hard and easy lengths, in seconds.
    public static let lengthChoices: [Int] = [10, 15, 20, 30, 40, 45, 60, 90, 120, 150, 180, 240, 300, 360, 480, 600]
    /// The editor's choices for warm-up and cool-down, in seconds (0 = none).
    public static let edgeChoices: [Int] = [0, 60, 120, 180, 300, 420, 600]

    public var segments: [IntervalSegment] {
        var list: [IntervalSegment] = []
        var start = 0
        func add(_ kind: IntervalSegment.Kind, _ seconds: Int, round: Int) {
            guard seconds > 0 else { return }
            list.append(IntervalSegment(kind: kind, seconds: seconds, round: round, start: start))
            start += seconds
        }
        add(.warmUp, warmUp, round: 0)
        for round in 1...max(1, rounds) {
            add(.hard, hard, round: round)
            add(.easy, easy, round: round)
        }
        add(.coolDown, coolDown, round: 0)
        return list
    }

    public var totalSeconds: Int {
        segments.reduce(0) { $0 + $1.seconds }
    }

    /// Whole minutes, rounded, for showing and logging.
    public var totalMinutes: Int {
        Int((Double(totalSeconds) / 60).rounded())
    }

    /// "4 min hard, 3 min easy, 4 rounds · 28 min"
    public var summary: String {
        var parts: [String] = []
        if warmUp > 0 { parts.append("\(Self.shortLength(warmUp)) warm-up") }
        parts.append("\(Self.shortLength(hard)) \(hardLabel.lowercased())")
        if easy > 0 { parts.append("\(Self.shortLength(easy)) \(easyLabel.lowercased())") }
        parts.append(rounds == 1 ? "1 round" : "\(rounds) rounds")
        if coolDown > 0 { parts.append("\(Self.shortLength(coolDown)) cool-down") }
        return parts.joined(separator: ", ") + " · \(totalMinutes) min"
    }

    public func label(for kind: IntervalSegment.Kind) -> String {
        switch kind {
        case .warmUp: return "Warm up"
        case .hard: return hardLabel
        case .easy: return easyLabel
        case .coolDown: return "Cool down"
        }
    }

    /// The part running `elapsed` seconds in, or nil once it's all done.
    public func segment(at elapsed: Int) -> IntervalSegment? {
        guard elapsed >= 0 else { return segments.first }
        return segments.first { elapsed >= $0.start && elapsed < $0.start + $0.seconds }
    }

    /// "1:30", "45 sec", "4 min"
    public static func shortLength(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        if seconds % 60 == 0 { return "\(seconds / 60) min" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// "4 minutes", "30 seconds", "1 minute 30 seconds", for the voice.
    public static func spokenLength(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        var parts: [String] = []
        if minutes > 0 { parts.append(minutes == 1 ? "1 minute" : "\(minutes) minutes") }
        if rest > 0 { parts.append(rest == 1 ? "1 second" : "\(rest) seconds") }
        return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
    }
}

public struct IntervalSegment: Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case warmUp, hard, easy, coolDown
    }

    public let kind: Kind
    public let seconds: Int
    /// 1-based for hard and easy parts; 0 for the warm-up and cool-down.
    public let round: Int
    /// Seconds from the start of the whole timer.
    public let start: Int

    public var end: Int { start + seconds }
}

/// What the voice says, and when, counted in seconds from the start.
public struct IntervalCue: Equatable, Sendable {
    public enum Sound: Equatable, Sendable {
        /// A new part starts: chime and buzz, then the words.
        case change
        /// Words only.
        case voice
    }

    public let at: Int
    public let text: String
    public let sound: Sound

    /// Every cue for a plan, in time order: each part is announced with its
    /// length (and the round), then "Halfway" on parts of 2 minutes or more,
    /// "30 seconds left" on parts over a minute, "10 seconds, next ..." and a
    /// 3, 2, 1 count before each change, and "Done" at the end.
    public static func cues(for plan: IntervalPlan) -> [IntervalCue] {
        let segments = plan.segments
        var cues: [IntervalCue] = []
        for (index, segment) in segments.enumerated() {
            let label = plan.label(for: segment.kind)
            var opening = "\(label), \(IntervalPlan.spokenLength(segment.seconds))."
            if segment.kind == .hard {
                opening = "Round \(segment.round) of \(plan.rounds). " + opening
            }
            cues.append(IntervalCue(at: segment.start, text: opening, sound: .change))
            if segment.seconds >= 120 {
                cues.append(IntervalCue(at: segment.start + segment.seconds / 2, text: "Halfway.", sound: .voice))
            }
            if segment.seconds > 60 {
                cues.append(IntervalCue(at: segment.end - 30, text: "30 seconds left.", sound: .voice))
            }
            let next = index + 1 < segments.count ? plan.label(for: segments[index + 1].kind) : nil
            if segment.seconds >= 20 {
                let text = next.map { "10 seconds. Next, \($0.lowercased())." } ?? "10 seconds to go."
                cues.append(IntervalCue(at: segment.end - 10, text: text, sound: .voice))
            }
            if segment.seconds >= 8 {
                for count in [3, 2, 1] {
                    cues.append(IntervalCue(at: segment.end - count, text: "\(count)", sound: .voice))
                }
            }
        }
        cues.append(IntervalCue(at: plan.totalSeconds, text: "Done. Great work.", sound: .change))
        return cues.sorted { $0.at < $1.at }
    }
}
