import Foundation

/// The clock every place runs on. Hours are Indiana hours wherever the phone is.
public enum LocalTime {
    public static let zone = TimeZone(identifier: "America/Indiana/Indianapolis") ?? .current

    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    public static func text(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// "9 AM" or "9:15 AM".
    public static func clock(_ date: Date) -> String {
        calendar.component(.minute, from: date) == 0 ? text(date, "h a") : text(date, "h:mm a")
    }
}

public enum What: Codable, Equatable, Sendable {
    case surprise
    case anything
    case category(PlaceCategory)

    public var phrase: String {
        switch self {
        case .surprise: return "somewhere fun"
        case .anything: return "anywhere"
        case .category(let category): return category.phrase
        }
    }
}

public enum DayPart: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning, afternoon, evening

    public var id: Self { self }
    public var title: String { rawValue.capitalized }

    public var hours: (from: Int, to: Int) {
        switch self {
        case .morning: return (9, 12)
        case .afternoon: return (12, 17)
        case .evening: return (17, 20)
        }
    }
}

/// A stretch of one day: `start` is the earliest you'd leave home.
public struct TimeSlot: Equatable, Sendable {
    public let start: Date
    public let end: Date
}

public enum When: Codable, Equatable, Sendable {
    case rightNow, today, tomorrow, weekend, week
    case custom(day: Date, part: DayPart)

    public var phrase: String {
        switch self {
        case .rightNow: return "right now"
        case .today: return "today"
        case .tomorrow: return "tomorrow"
        case .weekend: return "this weekend"
        case .week: return "this week"
        case .custom(let day, let part): return "on \(LocalTime.text(day, "EEE, MMM d")) in the \(part.rawValue)"
        }
    }

    /// Indoor places move up in bad weather only when you're going soon.
    public var isSoon: Bool {
        self == .rightNow || self == .today
    }

    /// A date that has passed becomes today.
    public func current(now: Date) -> When {
        if case .custom(let day, _) = self,
           LocalTime.calendar.startOfDay(for: day) < LocalTime.calendar.startOfDay(for: now) {
            return .today
        }
        return self
    }

    /// The times to try, soonest first. Days run 9 AM to 8 PM.
    public func slots(now: Date) -> [TimeSlot] {
        let calendar = LocalTime.calendar
        let today = calendar.startOfDay(for: now)

        func day(_ offset: Int, from: Int = 9, to: Int = 20) -> TimeSlot? {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: from, minute: 0, second: 0, of: date),
                  let end = calendar.date(bySettingHour: to, minute: 0, second: 0, of: date)
            else { return nil }
            let begin = max(start, now)
            return begin < end ? TimeSlot(start: begin, end: end) : nil
        }

        switch self {
        case .rightNow:
            return [TimeSlot(start: now, end: now.addingTimeInterval(4 * 3600))]
        case .today:
            return [day(0)].compactMap { $0 }
        case .tomorrow:
            return [day(1)].compactMap { $0 }
        case .weekend:
            // 1 is Sunday, 7 is Saturday.
            let weekday = calendar.component(.weekday, from: now)
            let offsets = weekday == 1 ? [0] : [7 - weekday, 8 - weekday]
            let slots = offsets.compactMap { day($0) }
            // Late on Sunday, "this weekend" means the next one.
            return slots.isEmpty ? [day(6), day(7)].compactMap { $0 } : slots
        case .week:
            return (0..<7).compactMap { day($0) }
        case .custom(let date, let part):
            let offset = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
            return [day(max(0, offset), from: part.hours.from, to: part.hours.to)].compactMap { $0 }
        }
    }
}

public struct Town: Sendable, Identifiable, Equatable {
    public let name: String
    public let point: GeoPoint
    public var id: String { name }

    /// Fishers first.
    public static let all: [Town] = [
        Town(name: "Fishers", point: GeoPoint(lat: 39.9568, lon: -86.0134)),
        Town(name: "Carmel", point: GeoPoint(lat: 39.9784, lon: -86.1180)),
        Town(name: "Noblesville", point: GeoPoint(lat: 40.0456, lon: -86.0086)),
        Town(name: "Westfield", point: GeoPoint(lat: 40.0428, lon: -86.1275)),
        Town(name: "McCordsville", point: GeoPoint(lat: 39.9089, lon: -85.9227)),
        Town(name: "Fortville", point: GeoPoint(lat: 39.9320, lon: -85.8477)),
        Town(name: "North Indianapolis", point: GeoPoint(lat: 39.9100, lon: -86.1000)),
    ]

    /// Rough centers of nearby ZIP codes, so typing one works offline.
    public static let zips: [String: GeoPoint] = [
        "46032": GeoPoint(lat: 39.966, lon: -86.149), "46033": GeoPoint(lat: 39.972, lon: -86.089),
        "46034": GeoPoint(lat: 40.124, lon: -86.013), "46037": GeoPoint(lat: 39.962, lon: -85.939),
        "46038": GeoPoint(lat: 39.957, lon: -86.014), "46040": GeoPoint(lat: 39.932, lon: -85.848),
        "46055": GeoPoint(lat: 39.909, lon: -85.923), "46060": GeoPoint(lat: 40.047, lon: -85.996),
        "46062": GeoPoint(lat: 40.070, lon: -86.067), "46074": GeoPoint(lat: 40.035, lon: -86.170),
        "46240": GeoPoint(lat: 39.905, lon: -86.129), "46250": GeoPoint(lat: 39.904, lon: -86.069),
        "46256": GeoPoint(lat: 39.907, lon: -85.996),
    ]
}

/// Where the drive starts.
public struct Origin: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case nearMe, town, zip, map }

    public var kind: Kind
    public var label: String
    public var point: GeoPoint

    public init(kind: Kind, label: String, point: GeoPoint) {
        self.kind = kind
        self.label = label
        self.point = point
    }

    public static let fishers = Origin(kind: .town, label: "Fishers", point: Town.all[0].point)

    public var phrase: String {
        switch kind {
        case .nearMe: return "where we are"
        case .town, .zip: return label
        case .map: return "a spot on the map"
        }
    }
}

public struct Refine: Codable, Equatable, Sendable {
    public var freeOnly = false
    public var indoorsOnly = false
    public var strollerOnly = false
    /// 15, 30, or nil for any distance.
    public var maxDrive: Int?
    /// Minutes after midnight, or nil.
    public var homeBy: Int?

    public init(freeOnly: Bool = false, indoorsOnly: Bool = false, strollerOnly: Bool = false,
                maxDrive: Int? = nil, homeBy: Int? = nil) {
        self.freeOnly = freeOnly
        self.indoorsOnly = indoorsOnly
        self.strollerOnly = strollerOnly
        self.maxDrive = maxDrive
        self.homeBy = homeBy
    }
}

public struct Query: Codable, Equatable, Sendable {
    public var who: Set<AgeBand>
    public var what: What
    public var when: When
    public var origin: Origin
    public var refine: Refine

    public init(who: Set<AgeBand>, what: What = .surprise, when: When = .today,
                origin: Origin = .fishers, refine: Refine = Refine()) {
        self.who = who
        self.what = what
        self.when = when
        self.origin = origin
        self.refine = refine
    }

    public var kids: [AgeBand] { who.sorted() }
}

/// The four blanks in "I want to take my ___ to ___ ___ starting from ___".
public enum Slot: Int, CaseIterable, Codable, Sendable {
    case who, what, when, place
}

public struct SentencePart: Equatable, Sendable {
    public let text: String
    /// The blank this fills, or nil for the words around the blanks.
    public let slot: Slot?
    public let filled: Bool

    public init(text: String, slot: Slot?, filled: Bool) {
        self.text = text
        self.slot = slot
        self.filled = filled
    }
}

public enum Sentence {
    public static func whoPhrase(_ who: Set<AgeBand>) -> String {
        let nouns = who.sorted().map(\.noun)
        switch nouns.count {
        case 0: return "kids"
        case 1: return nouns[0]
        case 2: return nouns.joined(separator: " and ")
        default: return nouns.dropLast().joined(separator: ", ") + " and " + nouns[nouns.count - 1]
        }
    }

    public static func parts(who: Set<AgeBand>, what: What?, when: When?, origin: Origin?) -> [SentencePart] {
        func words(_ text: String) -> SentencePart { SentencePart(text: text, slot: nil, filled: true) }
        func blank(_ slot: Slot, _ text: String?) -> SentencePart {
            SentencePart(text: text ?? "_____", slot: slot, filled: text != nil)
        }
        return [
            words("I want to take my"),
            blank(.who, who.isEmpty ? nil : whoPhrase(who)),
            words("to"),
            blank(.what, what?.phrase),
            blank(.when, when?.phrase),
            words("starting from"),
            blank(.place, origin?.phrase),
        ]
    }

    public static func text(_ query: Query) -> String {
        parts(who: query.who, what: query.what, when: query.when, origin: query.origin)
            .map(\.text).joined(separator: " ")
    }
}
