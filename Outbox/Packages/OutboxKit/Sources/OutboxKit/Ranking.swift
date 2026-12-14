import Foundation

/// What the ranking needs to know about a follow-up note.
public struct FollowUpInfo: Equatable, Sendable {
    public var text: String
    public var dueDate: Date?
    public var isGoodNews: Bool
    public var done: Bool

    public init(text: String, dueDate: Date? = nil, isGoodNews: Bool = false, done: Bool = false) {
        self.text = text
        self.dueDate = dueDate
        self.isGoodNews = isGoodNews
        self.done = done
    }
}

/// What the ranking needs to know about a draft addressed to the person.
public struct DraftInfo: Equatable, Sendable {
    public var status: DraftStatus
    public var readySince: Date?
    public var scheduledAt: Date?

    public init(status: DraftStatus, readySince: Date? = nil, scheduledAt: Date? = nil) {
        self.status = status
        self.readySince = readySince
        self.scheduledAt = scheduledAt
    }
}

/// One person, as the ranking sees them.
public struct PersonInfo: Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var cadence: Cadence
    public var closeness: Closeness
    public var birthday: MonthDay?
    public var lastReachedAt: Date?
    public var createdAt: Date
    public var snoozedUntil: Date?
    public var followUps: [FollowUpInfo]
    public var drafts: [DraftInfo]

    public init(id: UUID = UUID(), name: String, cadence: Cadence = .monthly, closeness: Closeness = .good,
                birthday: MonthDay? = nil, lastReachedAt: Date? = nil, createdAt: Date, snoozedUntil: Date? = nil,
                followUps: [FollowUpInfo] = [], drafts: [DraftInfo] = []) {
        self.id = id
        self.name = name
        self.cadence = cadence
        self.closeness = closeness
        self.birthday = birthday
        self.lastReachedAt = lastReachedAt
        self.createdAt = createdAt
        self.snoozedUntil = snoozedUntil
        self.followUps = followUps
        self.drafts = drafts
    }

    public func isSnoozed(at now: Date) -> Bool {
        (snoozedUntil ?? .distantPast) > now
    }
}

/// Why someone is on Today. Each case is one part of the score.
public enum Reason: Equatable, Sendable {
    /// `days` since the last contact (or since they were added, when `neverReached`).
    case overdue(days: Int, ratio: Double, neverReached: Bool)
    case birthday(daysAway: Int, date: Date)
    case followUp(text: String, isGoodNews: Bool, due: Date)
    case readyDraft(since: Date)
    case missedSchedule(at: Date)
}

public struct Contribution: Equatable, Sendable {
    public var reason: Reason
    public var points: Double
}

/// A person's place on Today: their score, what it's made of, and how to explain it.
public struct Ranking: Equatable, Sendable {
    public var personID: UUID
    public var name: String
    public var score: Double
    /// Biggest first.
    public var contributions: [Contribution]
    public var isSnoozed: Bool
    /// The biggest contributor in plain words, such as "3 weeks since you checked in".
    public var reasonText: String
    public var suggestedType: MessageType
    /// A one-line nudge such as "Follow-up: ask how the move went."
    public var hint: String

    public var topReason: Reason? { contributions.first?.reason }
}

/// The Today ranking. One small, pure function (`score`) with the brief's numbers, so it can be tested.
public enum Ranker {
    /// Overdue only counts once days since contact pass this share of the cadence.
    public static let overdueThreshold = 0.8
    public static let birthdaySoonPoints = 2.0
    public static let birthdayTodayPoints = 3.0
    public static let birthdayWindowDays = 3
    public static let followUpPoints = 1.5
    public static let readyDraftPoints = 1.0
    public static let readyDraftDays = 2
    public static let missedPoints = 1.5

    /// Scores one person. Snoozed people still get a score (People sorts by it) but are flagged.
    public static func score(_ person: PersonInfo, now: Date, calendar: Calendar) -> Ranking {
        var parts: [Contribution] = []

        // Birthday within 3 days, more on the day.
        if let birthday = person.birthday {
            let away = birthday.daysUntil(from: now, calendar: calendar)
            if away <= birthdayWindowDays {
                let date = calendar.date(byAdding: .day, value: away, to: calendar.startOfDay(for: now)) ?? now
                parts.append(Contribution(reason: .birthday(daysAway: away, date: date),
                                          points: away == 0 ? birthdayTodayPoints : birthdaySoonPoints))
            }
        }

        // An open follow-up dated today or tomorrow (or one that slipped past, still open). Earliest first.
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let dueFollowUps = person.followUps
            .filter { !$0.done && $0.dueDate != nil && calendar.startOfDay(for: $0.dueDate!) <= tomorrow }
            .sorted { $0.dueDate! < $1.dueDate! }
        if let followUp = dueFollowUps.first {
            parts.append(Contribution(reason: .followUp(text: followUp.text, isGoodNews: followUp.isGoodNews, due: followUp.dueDate!),
                                      points: followUpPoints))
        }

        // A scheduled draft whose time passed without being sent.
        if let missed = person.drafts
            .filter({ $0.status == .scheduled && ($0.scheduledAt ?? .distantFuture) < now })
            .compactMap(\.scheduledAt).min() {
            parts.append(Contribution(reason: .missedSchedule(at: missed), points: missedPoints))
        }

        // A draft marked ready two or more days ago.
        if let since = person.drafts
            .filter({ $0.status == .ready })
            .compactMap(\.readySince)
            .filter({ Phrases.daysBetween($0, and: now, calendar: calendar) >= readyDraftDays })
            .min() {
            parts.append(Contribution(reason: .readyDraft(since: since), points: readyDraftPoints))
        }

        // Overdue against the cadence, weighted by closeness.
        let neverReached = person.lastReachedAt == nil
        let last = person.lastReachedAt ?? person.createdAt
        let days = max(0, Phrases.daysBetween(last, and: now, calendar: calendar))
        let ratio = Double(days) / person.cadence.days
        if ratio > overdueThreshold {
            parts.append(Contribution(reason: .overdue(days: days, ratio: ratio, neverReached: neverReached),
                                      points: ratio * person.closeness.weight))
        }

        // Biggest first; ties keep the order above (birthday, follow-up, missed, ready, overdue).
        let ordered = parts.enumerated()
            .sorted { $0.element.points != $1.element.points ? $0.element.points > $1.element.points : $0.offset < $1.offset }
            .map(\.element)

        let type = TypeSuggester.suggest(from: ordered.map(\.reason))
        let reasonText = ordered.first.map { describe($0.reason, now: now, calendar: calendar) } ?? "Nothing due"
        return Ranking(personID: person.id, name: person.name,
                       score: ordered.reduce(0) { $0 + $1.points },
                       contributions: ordered,
                       isSnoozed: person.isSnoozed(at: now),
                       reasonText: reasonText,
                       suggestedType: type,
                       hint: TypeSuggester.hint(type: type, reasons: ordered.map(\.reason), now: now, calendar: calendar))
    }

    /// Everyone, highest score first (snoozed included). Ties go by name.
    public static func all(_ people: [PersonInfo], now: Date, calendar: Calendar) -> [Ranking] {
        people.map { score($0, now: now, calendar: calendar) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Today's "Reach out today" list: not snoozed, something due, best first, at most `limit`.
    public static func today(_ people: [PersonInfo], now: Date, calendar: Calendar, limit: Int = 5) -> [Ranking] {
        Array(all(people, now: now, calendar: calendar).filter { !$0.isSnoozed && $0.score > 0 }.prefix(limit))
    }

    /// One reason in plain words.
    public static func describe(_ reason: Reason, now: Date, calendar: Calendar) -> String {
        switch reason {
        case let .overdue(days, _, neverReached):
            return neverReached ? "\(Phrases.span(days: days)) since you added them" : "\(Phrases.span(days: days)) since you checked in"
        case let .birthday(daysAway, date):
            switch daysAway {
            case 0: return "Birthday today"
            case 1: return "Birthday tomorrow"
            default: return "Birthday \(Phrases.weekday(date, calendar: calendar))"
            }
        case let .followUp(text, _, _):
            return TextBits.sentence(text)
        case let .readyDraft(since):
            return "Ready since \(Phrases.pastDay(since, now: now, calendar: calendar)). Send it?"
        case let .missedSchedule(at):
            return Phrases.wasDue(at, now: now, calendar: calendar)
        }
    }
}

/// The message type to suggest, without AI, from the reasons someone is on Today.
public enum TypeSuggester {
    /// More than this many cadences overdue suggests making a plan instead of a check-in.
    public static let makePlanRatio = 2.0

    /// Uses the top reason that says something about the message. A ready or missed draft
    /// already has its own words, so those are skipped for the next reason.
    public static func suggest(from reasons: [Reason]) -> MessageType {
        for reason in reasons {
            switch reason {
            case .birthday: return .birthday
            case let .followUp(_, isGoodNews, _): return isGoodNews ? .congrats : .followUp
            case let .overdue(_, ratio, _): return ratio > makePlanRatio ? .makePlan : .checkIn
            case .readyDraft, .missedSchedule: continue
            }
        }
        return .checkIn
    }

    /// One line shown under the chip, such as "Follow-up: ask how the move went."
    public static func hint(type: MessageType, reasons: [Reason], now: Date, calendar: Calendar) -> String {
        let followUp = reasons.lazy.compactMap { reason -> String? in
            if case let .followUp(text, _, _) = reason { return text } else { return nil }
        }.first
        let overdueDays = reasons.lazy.compactMap { reason -> Int? in
            if case let .overdue(days, _, _) = reason { return days } else { return nil }
        }.first
        switch type {
        case .birthday:
            return "Birthday: wish them a happy birthday."
        case .followUp:
            return followUp.map { "Follow-up: \(TextBits.withPeriod(TextBits.lowerFirst($0)))" } ?? "Follow-up: ask how it went."
        case .congrats:
            return followUp.map { "Congrats: \(TextBits.withPeriod(TextBits.lowerFirst($0)))" } ?? "Congrats: tell them you're happy for them."
        case .checkIn:
            if let days = overdueDays { return "Check in: it's been \(Phrases.span(days: days)). A quick hello is plenty." }
            return "Check in: a quick hello is plenty."
        case .makePlan:
            return "Make a plan: it's been a while. Suggest a time to get together."
        case .thinkingOfYou:
            return "Thinking of you: say what reminded you of them."
        }
    }
}
