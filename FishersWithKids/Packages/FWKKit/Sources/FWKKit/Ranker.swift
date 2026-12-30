import Foundation

/// When you'd leave, get there, leave there and be home.
public struct VisitPlan: Equatable, Sendable {
    public let leaveBy: Date
    public let arrive: Date
    public let leavePlace: Date
    public let home: Date
    /// When the place closes that day, or nil when hours aren't listed.
    public let closes: Date?

    public var minutesThere: Int { Int(leavePlace.timeIntervalSince(arrive) / 60) }
}

public struct Candidate: Identifiable, Equatable, Sendable {
    public let place: Place
    public let drive: Int
    public let plan: VisitPlan
    public let hoursConfirmed: Bool
    /// Every kid's band is one the place suits.
    public let coversEveryKid: Bool
    public let score: Double
    public let openStatus: String
    public let reason: String

    public var id: String { place.id }
}

extension Candidate: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(place.id)
    }
}

public enum OpenHours {
    /// Opening and closing on the day of `date`, or nil when closed that day.
    public static func interval(_ hours: WeeklyHours, on date: Date) -> (open: Date, close: Date)? {
        let calendar = LocalTime.calendar
        let month = calendar.component(.month, from: date)
        if !hours.months.isEmpty && !hours.months.contains(month) { return nil }
        let key = WeeklyHours.dayKeys[calendar.component(.weekday, from: date) - 1]
        guard let times = hours.days[key], times.count == 2,
              let open = time(times[0], on: date), let close = time(times[1], on: date), open < close
        else { return nil }
        return (open, close)
    }

    static func time(_ text: String, on date: Date) -> Date? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        let start = LocalTime.calendar.startOfDay(for: date)
        return LocalTime.calendar.date(byAdding: .minute, value: parts[0] * 60 + parts[1], to: start)
    }

    public static func status(_ place: Place, plan: VisitPlan, now: Date) -> String {
        guard let hours = place.hours, plan.closes != nil,
              let day = interval(hours, on: plan.arrive) else { return "Hours not listed" }
        let calendar = LocalTime.calendar
        let sure = hours.confirmed ? "" : " (not confirmed)"
        if calendar.isDate(plan.arrive, inSameDayAs: now) {
            if now >= day.open && now < day.close { return "Open now until \(LocalTime.clock(day.close))" + sure }
            return "Opens \(LocalTime.clock(day.open)) today" + sure
        }
        return "Open \(LocalTime.text(plan.arrive, "EEE")) \(LocalTime.clock(day.open))–\(LocalTime.clock(day.close))" + sure
    }
}

public enum Ranker {
    public static let deckSize = 12
    public static let fewCards = 5
    public static let maxInARow = 2
    public static let maxPerCategory = 4
    /// The shortest visit worth driving to.
    public static let shortestVisit = 30

    /// The first time in the request when this place works, or nil when it's
    /// closed then, or you couldn't be home in time.
    public static func plan(for place: Place, query: Query, now: Date) -> VisitPlan? {
        let drive = Double(query.origin.point.driveMinutes(to: place.point) * 60)
        for slot in query.when.slots(now: now) {
            var arrive = slot.start.addingTimeInterval(drive)
            var latest = slot.end
            var closes: Date?
            if let hours = place.hours, !hours.days.isEmpty {
                guard let day = OpenHours.interval(hours, on: slot.start) else { continue }
                arrive = max(arrive, day.open)
                latest = min(latest, day.close)
                closes = day.close
            }
            // "Right now" means leaving now, not waiting around for opening time.
            if query.when == .rightNow && arrive > slot.start.addingTimeInterval(drive + 20 * 60) { continue }
            if let homeBy = query.refine.homeBy {
                let midnight = LocalTime.calendar.startOfDay(for: slot.start)
                latest = min(latest, midnight.addingTimeInterval(Double(homeBy * 60) - drive))
            }
            let room = latest.timeIntervalSince(arrive) / 60
            if room < Double(shortestVisit) { continue }
            let stay = min(Double(place.visitMinutes), room)
            let leave = arrive.addingTimeInterval(stay * 60)
            return VisitPlan(leaveBy: arrive.addingTimeInterval(-drive), arrive: arrive, leavePlace: leave,
                             home: leave.addingTimeInterval(drive), closes: closes)
        }
        return nil
    }

    /// The card for one place, or nil when it doesn't belong in this deck.
    public static func candidate(_ place: Place, query: Query, now: Date,
                                 badWeather: Bool, never: Set<String>) -> Candidate? {
        if never.contains(place.id) { return nil }
        if case .category(let wanted) = query.what, place.category != wanted { return nil }
        if let limit = place.ageHardLimit, query.who.contains(where: limit.excludes) { return nil }
        let refine = query.refine
        if refine.freeOnly && place.cost != .free { return nil }
        if refine.indoorsOnly && place.setting == .outdoor { return nil }
        if refine.strollerOnly && !place.strollerFriendly { return nil }
        let drive = query.origin.point.driveMinutes(to: place.point)
        if let max = refine.maxDrive, drive > max { return nil }
        guard let plan = plan(for: place, query: query, now: now) else { return nil }

        let confirmed = place.hours?.confirmed == true && plan.closes != nil
        let covers = !place.ageBands.isEmpty && query.who.allSatisfy(place.ageBands.contains)
        let indoorBoost = badWeather && query.when.isSoon
        // One star is worth 20 minutes of driving.
        var score = place.stars * 10 - Double(drive) * 0.5
        if indoorBoost {
            if place.setting == .indoor { score += 15 }
            if place.setting == .both { score += 8 }
        }
        return Candidate(place: place, drive: drive, plan: plan, hoursConfirmed: confirmed,
                         coversEveryKid: covers, score: score,
                         openStatus: OpenHours.status(place, plan: plan, now: now),
                         reason: reason(place, drive: drive, covers: covers, kids: query.who.count,
                                        badWeather: indoorBoost))
    }

    static func reason(_ place: Place, drive: Int, covers: Bool, kids: Int, badWeather: Bool) -> String {
        if badWeather && place.setting == .indoor { return "Indoors, good for today's weather" }
        if covers && kids > 1 { return kids == 2 ? "Suits both kids" : "Suits all \(kids) kids" }
        if drive <= 8 { return "Close by, about \(drive) minutes" }
        if place.stars >= 4.7 { return "Parents rate it highly" }
        if place.cost == .free { return "Free" }
        if covers { return "A good age fit" }
        return "Something different"
    }

    /// Confirmed hours first, then places that suit every kid, then stars
    /// balanced against the drive.
    public static func ranked(_ places: [Place], query: Query, now: Date,
                              badWeather: Bool = false, never: Set<String> = []) -> [Candidate] {
        places.compactMap { candidate($0, query: query, now: now, badWeather: badWeather, never: never) }
            .sorted { a, b in
                if a.hoursConfirmed != b.hoursConfirmed { return a.hoursConfirmed }
                if a.coversEveryKid != b.coversEveryKid { return a.coversEveryKid }
                if a.score != b.score { return a.score > b.score }
                return a.id < b.id
            }
    }

    public static func deck(_ places: [Place], query: Query, now: Date,
                            badWeather: Bool = false, never: Set<String> = []) -> [Candidate] {
        let all = ranked(places, query: query, now: now, badWeather: badWeather, never: never)
        guard query.what == .surprise else { return Array(all.prefix(deckSize)) }
        return mixed(all)
    }

    /// Surprise me: at most two in a row and four in all from one category.
    static func mixed(_ ranked: [Candidate]) -> [Candidate] {
        var remaining = ranked
        var deck: [Candidate] = []
        var counts: [PlaceCategory: Int] = [:]
        while deck.count < deckSize {
            let lastTwo = deck.suffix(maxInARow).map(\.place.category)
            let index = remaining.firstIndex { card in
                let category = card.place.category
                if counts[category, default: 0] >= maxPerCategory { return false }
                return !(lastTwo.count == maxInARow && lastTwo.allSatisfy { $0 == category })
            }
            guard let index else { break }
            let card = remaining.remove(at: index)
            counts[card.place.category, default: 0] += 1
            deck.append(card)
        }
        return deck
    }

    public struct Widened: Equatable, Sendable {
        public let query: Query
        /// What was loosened, for the button's caption.
        public let changes: [String]
        public let count: Int

        public init(query: Query, changes: [String], count: Int) {
            self.query = query
            self.changes = changes
            self.count = count
        }
    }

    /// Loosens one thing at a time until there are enough cards, or there's
    /// nothing left to loosen. Never brings back a Never or breaks an age rule.
    /// Nil when widening wouldn't add a card.
    public static func widen(_ places: [Place], query: Query, now: Date,
                             badWeather: Bool = false, never: Set<String> = []) -> Widened? {
        func count(_ q: Query) -> Int {
            deck(places, query: q, now: now, badWeather: badWeather, never: never).count
        }
        let start = count(query)
        var next = query
        var changes: [String] = []
        let steps: [(inout Query) -> String?] = [
            { q in guard q.refine.maxDrive != nil else { return nil }; q.refine.maxDrive = nil; return "any drive time" },
            { q in
                guard case .category = q.what else { return nil }
                q.what = .surprise
                return "any kind of place"
            },
            { q in
                guard q.refine.freeOnly || q.refine.indoorsOnly || q.refine.strollerOnly else { return nil }
                q.refine.freeOnly = false
                q.refine.indoorsOnly = false
                q.refine.strollerOnly = false
                return "Refine switches off"
            },
            { q in guard q.refine.homeBy != nil else { return nil }; q.refine.homeBy = nil; return "no home-by time" },
            { q in guard q.when != .week else { return nil }; q.when = .week; return "any day this week" },
        ]
        var best = start
        for step in steps where best < fewCards {
            var trial = next
            guard let change = step(&trial) else { continue }
            let found = count(trial)
            next = trial
            changes.append(change)
            best = max(best, found)
        }
        let final = count(next)
        return final > start ? Widened(query: next, changes: changes, count: final) : nil
    }

    /// One line per kid for the card.
    public static func ageLine(_ band: AgeBand, place: Place) -> (text: String, fits: Bool?) {
        if place.ageBands.isEmpty { return ("\(band.title): Ages not confirmed", nil) }
        if place.ageBands.contains(band) { return ("\(band.title): good fit", true) }
        return ("\(band.title): not the main age", false)
    }
}
