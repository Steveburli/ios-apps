import Foundation

public enum What: Codable, Equatable, Sendable {
    case surprise
    case category(PlaceCategory)

    /// "to a playground". `labels` are the site's, "To a playground".
    public func phrase(labels: [String: String]) -> String {
        switch self {
        case .surprise: return "to somewhere fun"
        case .category(let category):
            let label = labels[category.id] ?? category.id
            return label.hasPrefix("To ") ? "to " + label.dropFirst(3) : label
        }
    }
}

public enum DayPart: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning, afternoon, evening

    public var id: Self { self }
    public var title: String { rawValue.capitalized }

    public var minutes: (from: Int, to: Int) {
        switch self {
        case .morning: return (360, 720)
        case .afternoon: return (720, 1020)
        case .evening: return (1020, 1320)
        }
    }
}

/// One day asked about, and the minutes that count on it.
public struct Span: Equatable, Sendable {
    public let day: Day
    public let from: Int
    public let to: Int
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

    /// Going soon: the weather counts, and Nap Math starts from the clock.
    public var isSoon: Bool {
        self == .rightNow || self == .today
    }

    /// A date that has passed becomes today.
    public func current(now: Date) -> When {
        if case .custom(let day, _) = self, Day(day) < Day(now) { return .today }
        return self
    }

    public func spans(now: Date) -> [Span] {
        let today = Day(now)
        let minute = LocalTime.minute(now)
        switch self {
        case .rightNow, .today:
            return [Span(day: today, from: minute, to: 1440)]
        case .tomorrow:
            return [Span(day: today.adding(1), from: 0, to: 1440)]
        case .week:
            return (0..<7).map { Span(day: today.adding($0), from: $0 == 0 ? minute : 0, to: 1440) }
        case .weekend:
            var saturday = today.adding((6 - today.weekday + 7) % 7)
            if today.weekday == 0 {
                if minute < 1020 { return [Span(day: today, from: minute, to: 1440)] }
                saturday = today.adding(6)
            }
            return [Span(day: saturday, from: saturday == today ? minute : 0, to: 1440),
                    Span(day: saturday.adding(1), from: 0, to: 1440)]
        case .custom(let date, let part):
            return [Span(day: Day(date), from: part.minutes.from, to: part.minutes.to)]
        }
    }
}

public struct Town: Sendable, Identifiable, Equatable {
    public let name: String
    public let point: GeoPoint
    public var id: String { name }

    private init(_ name: String, _ lat: Double, _ lon: Double) {
        self.name = name
        point = GeoPoint(lat: lat, lon: lon)
    }

    /// The website's list, Fishers first.
    public static let all: [Town] = [
        Town("Fishers", 39.9626, -85.9702), Town("Carmel", 39.9650, -86.1460),
        Town("Noblesville", 40.0351, -86.0023), Town("Westfield", 40.0392, -86.1514),
        Town("Indianapolis", 39.7685, -86.1581), Town("Lawrence", 39.8648, -85.9928),
        Town("McCordsville", 39.8930, -85.9163), Town("Fortville", 39.9233, -85.8453),
        Town("Pendleton", 40.0059, -85.7699), Town("Lapel", 40.0345, -85.8407),
        Town("Ingalls", 39.9806, -85.8196),
    ]
}

/// The area the site covers. A start outside it plans from the closest edge.
public enum Area {
    static let west = -86.33, south = 39.69, east = -85.70, north = 40.13

    public static func contains(_ point: GeoPoint) -> Bool {
        point.lon >= west && point.lon <= east && point.lat >= south && point.lat <= north
    }

    public static func clamped(_ point: GeoPoint) -> GeoPoint {
        GeoPoint(lat: min(north, max(south, point.lat)), lon: min(east, max(west, point.lon)))
    }
}

/// Where the drive starts.
public struct Origin: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case nearMe, town, zip, map }

    public var kind: Kind
    public var label: String
    public var point: GeoPoint
    /// Outside the area, so `point` is the closest edge.
    public var outside: Bool

    public init(kind: Kind, label: String, point: GeoPoint) {
        self.kind = kind
        self.label = label
        self.point = Area.clamped(point)
        outside = !Area.contains(point)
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
    /// For worship: "" for all, a tradition, or "lang:" and a language.
    public var faith: String

    public init(who: Set<AgeBand>, what: What = .surprise, when: When = .today,
                origin: Origin = .fishers, refine: Refine = Refine(), faith: String = "") {
        self.who = who
        self.what = what
        self.when = when
        self.origin = origin
        self.refine = refine
        self.faith = faith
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

    /// `whoDone` is true once the who screen is finished, so "my kids" reads as filled.
    public static func parts(who: Set<AgeBand>, what: What?, when: When?, origin: Origin?,
                             labels: [String: String], whoDone: Bool = true) -> [SentencePart] {
        func words(_ text: String) -> SentencePart { SentencePart(text: text, slot: nil, filled: true) }
        func blank(_ slot: Slot, _ text: String?) -> SentencePart {
            SentencePart(text: text ?? "_____", slot: slot, filled: text != nil)
        }
        return [
            words("I want to take my"),
            blank(.who, who.isEmpty && !whoDone ? nil : whoPhrase(who)),
            blank(.what, what?.phrase(labels: labels)),
            blank(.when, when?.phrase),
            words("starting from"),
            blank(.place, origin?.phrase),
        ]
    }

    public static func text(_ query: Query, labels: [String: String]) -> String {
        parts(who: query.who, what: query.what, when: query.when, origin: query.origin, labels: labels)
            .map(\.text).joined(separator: " ")
    }
}
