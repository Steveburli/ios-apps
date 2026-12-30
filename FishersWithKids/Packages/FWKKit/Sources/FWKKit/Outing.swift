import Foundation

/// A pick the family made, kept on the phone.
public struct PastOuting: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var placeID: String
    public var name: String
    public var date: Date

    public init(id: String = UUID().uuidString, placeID: String, name: String, date: Date) {
        self.id = id
        self.placeID = placeID
        self.name = name
        self.date = date
    }
}

/// When you'd leave, get there, leave there and be home.
public struct VisitPlan: Equatable, Sendable {
    public let leaveBy: Date
    public let arrive: Date
    public let leavePlace: Date
    public let home: Date

    public init(leaveBy: Date, arrive: Date, leavePlace: Date, home: Date) {
        self.leaveBy = leaveBy
        self.arrive = arrive
        self.leavePlace = leavePlace
        self.home = home
    }
}

public enum Outing {
    /// "Home for nap" and friends: 12:30, 5:30 and 7:30.
    static let homeTimes = [(750, "for nap"), (1050, "for dinner"), (1170, "for bedtime")]

    public struct NapMath: Equatable, Sendable {
        /// Minutes after midnight.
        public let leaveBy: Int
        public let what: String

        public var text: String {
            "Leave by \(LocalTime.clock(LocalTime.date(Day(2026, 6, 1), minute: leaveBy))) to be home \(what)"
        }
    }

    /// The first of nap, dinner or bedtime you can still make with an hour there.
    public static func napMath(drive: Int?, category: PlaceCategory, when: When, now: Date) -> NapMath? {
        guard let drive, !category.isSearch else { return nil }
        let need = Engine.doorMinutes + 2 * drive + 5 + 60
        let from = when.isSoon ? LocalTime.minute(now) : 0
        guard let (home, what) = homeTimes.first(where: { $0.0 - need >= from }) else { return nil }
        return NapMath(leaveBy: (home - need) / 5 * 5, what: what)
    }

    /// What the timing means for naps and bedtime, or nil when there's nothing to plan around.
    public static func napVerdict(_ plan: VisitPlan, kids: Set<AgeBand>) -> String? {
        let leave = LocalTime.minute(plan.leaveBy)
        var home = LocalTime.minute(plan.home)
        if Day(plan.home) != Day(plan.leaveBy) { home += 1440 }
        var naps: [(Int, Int, String)] = []
        if kids.contains(.baby) { naps.append((570, 630, "the morning nap")) }
        if kids.contains(.baby) || kids.contains(.toddler) { naps.append((780, 900, "the afternoon nap")) }
        let little = !kids.isDisjoint(with: [.baby, .toddler, .preschool, .grade])
        if little && home > 1170 { return "Home after bedtime, about \(LocalTime.clock(plan.home))" }
        if let nap = naps.first(where: { leave < $0.1 && home > $0.0 }) { return "Runs into \(nap.2)" }
        return naps.isEmpty && !little ? nil : "Clear of naps and bedtime"
    }

    /// "About $16 for 2 kids", only when the listed price is one simple
    /// per-child or per-person figure.
    public static func groupCost(_ place: Place, kids: Int) -> String? {
        let cost = (place.costText ?? "").lowercased()
        guard kids > 0, cost.filter({ $0 == "$" }).count == 1,
              let match = cost.range(of: "^\\$\\d+(\\.\\d{2})?\\s*(per|a|/|each)\\s*(child|kid|person)?",
                                     options: .regularExpression),
              let price = Double(cost[match].dropFirst().prefix { $0.isNumber || $0 == "." }) else { return nil }
        let everyone = cost[match].contains("person")
        let count = everyone ? kids + 2 : kids
        let total = Int((price * Double(count)).rounded(.up))
        if everyone { return "About $\(total) for \(kids) kids and 2 adults" }
        return "About $\(total) for \(kids) \(kids == 1 ? "kid" : "kids")"
    }

    /// A plain timetable for the itinerary and the calendar: leave when you can,
    /// stay about 75 minutes, drive home.
    public static func visit(_ card: Candidate, query: Query, engine: Engine) -> VisitPlan {
        let spans = query.when.spans(now: engine.now)
        let day = card.open.days.first ?? spans.first?.day ?? Day(engine.now)
        let drive = card.drive ?? 0
        let soon = query.when.isSoon && day == Day(engine.now)
        var blocks: [HoursBook.Block] = []
        if let slug = card.place.ref, let twin = engine.catalog.twins[slug] {
            blocks = engine.catalog.hours.blocks(slug: slug, category: twin.category, on: day) ?? []
        }
        var arrive: Int
        if soon {
            arrive = LocalTime.minute(engine.now) + Engine.doorMinutes + drive
        } else {
            arrive = max(10 * 60, spans.first { $0.day == day }?.from ?? 0)
        }
        var close = 24 * 60 - 1
        if let block = blocks.first(where: { $0.to > arrive }) {
            arrive = max(arrive, block.from)
            close = block.to
        }
        arrive = min(arrive, 23 * 60)
        let leave = max(arrive, min(arrive + 75, close))
        let start = LocalTime.date(day, minute: arrive)
        let end = LocalTime.date(day, minute: leave)
        return VisitPlan(leaveBy: start.addingTimeInterval(Double(-drive * 60)), arrive: start, leavePlace: end,
                         home: end.addingTimeInterval(Double(drive * 60)))
    }

    /// Treats and meals within 10 minutes of the pick, open then and allowed by
    /// age rules, best first.
    public static func halfDayOptions(after card: Candidate, query: Query, engine: Engine,
                                      never: Set<String>) -> [(place: Place, category: PlaceCategory, drive: Int)] {
        guard !card.category.isSearch, !card.category.isFood, let from = card.place.point else { return [] }
        var found: [(place: Place, category: PlaceCategory, drive: Int, score: Double)] = []
        var seen: Set<String> = [card.id]
        for category in [PlaceCategory.eatPlay, .treat] {
            for place in engine.catalog.places(in: category) {
                guard !seen.contains(place.id), !never.contains(place.id), let point = place.point else { continue }
                let minutes = from.driveMinutes(to: point)
                guard minutes <= 10, engine.status(place, category: category, query: query).level > 0,
                      !Engine.ageFit(place, kids: query.who).excluded else { continue }
                seen.insert(place.id)
                let stars = (place.stars ?? 0) > 0 ? place.stars! : 3
                found.append((place, category, minutes, stars - Double(minutes) / 5))
            }
        }
        return found.sorted { $0.score > $1.score }.map { ($0.place, $0.category, $0.drive) }
    }

    /// Outdoor kinds, for places the data doesn't tag as indoors.
    private static let outdoorKinds: Set<String> = [
        "playgrounds", "splash-pads", "nature-walk", "ride-bikes", "fishing", "sledding", "camp",
        "farm-orchard-animals", "farmers-market", "mini-golf-go-karts",
    ]

    /// Kinds that are indoors wherever they are.
    private static let indoorKinds: Set<String> = ["library", "kids-book-toy-store", "indoor-playgrounds", "kids-haircut"]

    /// True, false, or nil when the data doesn't say.
    public static func isIndoors(_ place: Place, category: PlaceCategory) -> Bool? {
        if place.has("indoors") || indoorKinds.contains(category.id) { return true }
        return outdoorKinds.contains(category.id) ? false : nil
    }

    public static func weatherTag(_ place: Place, category: PlaceCategory) -> String {
        switch isIndoors(place, category: category) {
        case true?: return "Indoor"
        case false?: return "Outdoor"
        case nil: return "Indoor or outdoor not listed"
        }
    }

    /// The plan as text, for Share and the calendar note.
    public static func shareText(place: Place, plan: VisitPlan, second: Place?, origin: Origin) -> String {
        var lines = [
            "\(place.name), \(LocalTime.text(plan.arrive, "EEEE, MMM d"))",
            "Leave about \(LocalTime.clock(plan.leaveBy)) from \(origin.phrase)",
        ]
        if !place.fullAddress.isEmpty { lines.append(place.fullAddress) }
        if let parking = place.practical("parking") { lines.append("Parking: \(parking)") }
        if let second { lines.append("Then: \(second.name)") }
        lines.append(place.webPage.absoluteString)
        return lines.joined(separator: "\n")
    }
}
