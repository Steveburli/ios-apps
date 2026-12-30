import Foundation

/// Rain or snow, very cold or very hot: indoor places move up.
public struct Weather: Equatable, Sendable {
    public let temperature: Double
    public let wet: Bool

    public init(temperature: Double, wet: Bool) {
        self.temperature = temperature
        self.wet = wet
    }

    public var isBad: Bool { wet || temperature < 35 || temperature > 90 }
}

/// Whether a place is open at the time asked about.
public struct OpenState: Equatable, Sendable {
    /// 2: posted hours say yes. 1: can't tell. 0: no.
    public let level: Int
    public let text: String
    /// The days it's open, when we know.
    public let days: [Day]

    public init(level: Int, text: String, days: [Day] = []) {
        self.level = level
        self.text = text
        self.days = days
    }
}

public struct AgeFit: Equatable, Sendable {
    public let rank: Int
    /// A stated age rule leaves out one of the kids.
    public let excluded: Bool
}

public struct Candidate: Identifiable, Equatable, Sendable {
    public let place: Place
    /// The kind it was found under.
    public let category: PlaceCategory
    public let open: OpenState
    public let fit: AgeFit
    public let score: Double
    public let drive: Int?
    public let reason: String

    public var id: String { place.id }
}

extension Candidate: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(place.id)
    }
}

/// The website's plan engine. See ENGINE.md.
public struct Engine: Sendable {
    public static let deckSize = 12
    public static let fewCards = 5
    public static let maxInARow = 2
    public static let maxPerCategory = 4
    public static let doorMinutes = 12

    public let catalog: Catalog
    public let now: Date
    public let weather: Weather?

    public init(catalog: Catalog, now: Date, weather: Weather? = nil) {
        self.catalog = catalog
        self.now = now
        self.weather = weather
    }

    // MARK: The season

    static func isSummer(_ day: Day) -> Bool { day.monthDay >= "05-15" && day.monthDay <= "10-14" }

    /// The homepage's five quick answers. The second follows the season.
    public func quickCategories() -> [PlaceCategory] {
        [.playgrounds, Self.isSummer(Day(now)) ? .splashPads : .indoorPlay, .eatPlay, .library, .museum]
    }

    // MARK: Open then

    private static let shutLabel = "closed (for|until|in 20)|permanently closed|temporarily closed|reopen(s|ing)|closed for the season"

    public func drive(_ place: Place, from origin: GeoPoint) -> Int? {
        // Campgrounds beyond both islands carry a routed time.
        if place.island == "none", let routed = place.drive, routed > 0 { return routed }
        return place.point.map { origin.driveMinutes(to: $0) }
    }

    private func isClosed(_ twin: Twin) -> Bool {
        let until = twin.closedUntil.trimmingCharacters(in: .whitespaces)
        if until.isEmpty { return false }
        if let day = Day(until) { return day >= Day(now) }
        return true
    }

    /// "MM-DD/MM-DD", which may wrap past New Year.
    private func offSeason(_ twin: Twin) -> Bool {
        let ends = twin.openSeason.split(separator: "/").map(String.init)
        guard ends.count == 2 else { return false }
        let today = Day(now).monthDay
        let open = ends[0] <= ends[1] ? today >= ends[0] && today <= ends[1] : today >= ends[0] || today <= ends[1]
        return !open
    }

    public func status(_ place: Place, category: PlaceCategory, query: Query) -> OpenState {
        let spans = query.when.spans(now: now)
        if let label = (place.labels ?? []).first(where: {
            $0.range(of: Self.shutLabel, options: [.regularExpression, .caseInsensitive]) != nil
        }) {
            return OpenState(level: 0, text: label)
        }
        if category == .splashPads && spans.allSatisfy({ !Self.isSummer($0.day) }) {
            return OpenState(level: 0, text: "Closed for the winter")
        }
        let twin = place.ref.flatMap { catalog.twins[$0] }
        if let twin, isClosed(twin) || (offSeason(twin) && spans.first?.day == Day(now)) {
            return OpenState(level: 0, text: "Closed then")
        }
        let unsure = OpenState(level: 1, text: "Hours not confirmed, check before you go")
        guard let twin, let slug = place.ref else { return unsure }

        let lead = query.when == .rightNow ? (drive(place, from: query.origin.point) ?? 0) + 60 : 0
        var known = false
        var hits: [Day] = []
        for span in spans {
            guard let blocks = catalog.hours.blocks(slug: slug, category: twin.category, on: span.day) else { continue }
            known = true
            let open = blocks.contains { block in
                query.when == .rightNow
                    ? span.from >= block.from && span.from + lead <= block.to
                    : block.to > span.from && block.from < span.to
            }
            if open { hits.append(span.day) }
        }
        if !known { return unsure }
        if hits.isEmpty { return OpenState(level: 0, text: "Not open then") }
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let text: String
        switch query.when {
        case .week, .weekend:
            text = hits.count >= 7 ? "Open every day" : "Open " + hits.map { names[$0.weekday] }.joined(separator: ", ")
        case .rightNow: text = "Open now"
        case .today: text = "Open today"
        case .tomorrow, .custom:
            text = "Open " + LocalTime.text(LocalTime.date(spans[0].day, minute: 720), "EEE, MMM d")
        }
        return OpenState(level: 2, text: text, days: hits)
    }

    // MARK: Ages

    public static func ageFit(_ place: Place, kids: Set<AgeBand>) -> AgeFit {
        guard !kids.isEmpty, place.ageBands != nil else { return AgeFit(rank: 0, excluded: false) }
        let fit = kids.filter(place.suits).count
        if place.ageHardLimit == true && fit < kids.count { return AgeFit(rank: -2, excluded: true) }
        var rank = fit == kids.count ? 2 : fit > 0 ? 1 : -1
        if kids.count > 1 && rank == 2 {
            let zones = place.ageZones ?? ""
            func has(_ pattern: String) -> Bool {
                zones.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
            }
            if has("toddler|tot |2\\s*(to|-)\\s*5") && has("5\\s*(to|-)\\s*12|big|grade|older|school") { rank = 3 }
        }
        return AgeFit(rank: rank, excluded: false)
    }

    /// The card's line for one kid. `fits` is nil when ages aren't confirmed.
    public static func ageLine(_ band: AgeBand, place: Place) -> (text: String, fits: Bool?) {
        guard place.ageBands != nil else { return ("\(band.title): Ages not confirmed", nil) }
        guard place.suits(band) else { return ("\(band.title): not listed for this age", false) }
        let zones = (place.ageZones ?? "").split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        let word = band.noun.split(separator: "-").first.map(String.init) ?? band.noun
        let zone = zones.first { zone in
            if zone.range(of: word, options: .caseInsensitive) != nil { return true }
            guard let match = zone.range(of: "\\d+\\s*(to|-)\\s*\\d+", options: .regularExpression) else { return false }
            let numbers = zone[match].split { !$0.isNumber }.compactMap { Int($0) }
            return numbers.count == 2 && numbers[0] < band.range.to && numbers[1] >= band.range.from
        }
        return ("\(band.title): \(zone ?? "fits")", true)
    }

    // MARK: Ranking

    var indoorBoost: Bool { weather?.isBad ?? false }

    private func candidate(_ place: Place, category: PlaceCategory, query: Query) -> Candidate {
        let open = status(place, category: category, query: query)
        let fit = Self.ageFit(place, kids: query.who)
        let minutes = drive(place, from: query.origin.point)
        let sure = place.confidence == "high" ? 1.0 : place.confidence == "low" ? 0.6 : 0.8
        let rated = (place.stars ?? 0) > 0
        var score = (rated ? place.stars! : 3) * (rated ? sure : 0.6)
        score -= Double(minutes ?? 0) / 8
        let boost = indoorBoost && query.when.isSoon && place.has("indoors")
        if boost { score += 2 }
        return Candidate(place: place, category: category, open: open, fit: fit, score: score, drive: minutes,
                         reason: reason(place, fit: fit, kids: query.who.count, drive: minutes, boost: boost))
    }

    private static let notesToOurselves = "polygon|dataset|verify|per muse"

    /// One short line: the parents' take, else what's there, else why it ranked.
    func reason(_ place: Place, fit: AgeFit, kids: Int, drive: Int?, boost: Bool) -> String {
        let take = place.card?.verdict?.take ?? place.parentTip ?? place.features?.first ?? ""
        var one = take
        if let end = one.range(of: "(?<=[.!?])\\s", options: .regularExpression) { one = String(one[..<end.lowerBound]) }
        if one.range(of: Self.notesToOurselves, options: [.regularExpression, .caseInsensitive]) != nil {
            one = place.features?.first ?? ""
        }
        if one.count > 130 {
            one = String(one.prefix(128))
            if let space = one.lastIndex(of: " ") { one = String(one[..<space]) }
            one += "…"
        }
        if !one.isEmpty { return one }
        if boost { return "Indoors, good for today's weather" }
        if fit.rank >= 2 && kids > 1 { return kids == 2 ? "Suits both kids" : "Suits all \(kids) kids" }
        if let drive, drive <= 8 { return "Close by, about \(drive) minutes" }
        return "Something different"
    }

    static func nameKey(_ name: String) -> String {
        String(name.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " })
    }

    static func ordered(_ a: Candidate, _ b: Candidate, search: Bool) -> Bool {
        if a.fit.excluded != b.fit.excluded { return b.fit.excluded }
        let ma = a.drive ?? 999, mb = b.drive ?? 999
        if search {
            let oa = a.open.level > 0, ob = b.open.level > 0
            if oa != ob { return oa }
            if a.fit.rank != b.fit.rank { return a.fit.rank > b.fit.rank }
        } else {
            if a.open.level != b.open.level { return a.open.level > b.open.level }
            if a.fit.rank != b.fit.rank { return a.fit.rank > b.fit.rank }
            if a.score != b.score { return a.score > b.score }
        }
        if ma != mb { return ma < mb }
        let na = nameKey(a.place.name), nb = nameKey(b.place.name)
        if na != nb { return na.unicodeScalars.lexicographicallyPrecedes(nb.unicodeScalars) }
        return a.place.id.unicodeScalars.lexicographicallyPrecedes(b.place.id.unicodeScalars)
    }

    /// Every place of the kind asked for, best first, open or not.
    public func ranked(_ query: Query) -> [Candidate] {
        let categories: [PlaceCategory]
        let search: Bool
        switch query.what {
        case .surprise:
            categories = quickCategories()
            search = false
        case .category(let category):
            categories = [category]
            search = category.isSearch
        }
        var seen: Set<String> = []
        var out: [Candidate] = []
        for category in categories {
            for place in catalog.places(in: category) where !seen.contains(place.id) {
                if category == .worship && !query.faith.isEmpty {
                    if query.faith.hasPrefix("lang:") {
                        if !(place.worship?.languages ?? []).contains(String(query.faith.dropFirst(5))) { continue }
                    } else if place.worship?.tradition != query.faith {
                        continue
                    }
                }
                seen.insert(place.id)
                out.append(candidate(place, category: category, query: query))
            }
        }
        return out.sorted { Self.ordered($0, $1, search: search) }
    }

    /// Nap Math leaves no room to get there, stay an hour and be home.
    private func missesHomeBy(_ card: Candidate, query: Query) -> Bool {
        guard let homeBy = query.refine.homeBy, !card.category.isSearch, let drive = card.drive else { return false }
        let from = query.when.isSoon ? LocalTime.minute(now) : 0
        return homeBy - (Self.doorMinutes + 2 * drive + 5 + 60) < from
    }

    /// The cards to swipe. `never` places are dropped; `recent` picks go to the back.
    public func deck(_ query: Query, never: Set<String> = [], recent: Set<String> = []) -> [Candidate] {
        let refine = query.refine
        var cards = ranked(query).filter { card in
            if card.open.level == 0 || card.fit.excluded || never.contains(card.id) { return false }
            if refine.freeOnly && !card.place.has("free") { return false }
            if refine.indoorsOnly && !card.place.has("indoors") { return false }
            if refine.strollerOnly && !card.place.has("stroller") { return false }
            if let most = refine.maxDrive {
                guard let drive = card.drive, drive <= most else { return false }
            }
            return !missesHomeBy(card, query: query)
        }
        cards = cards.filter { !recent.contains($0.id) } + cards.filter { recent.contains($0.id) }
        guard query.what == .surprise else { return Array(cards.prefix(Self.deckSize)) }
        return Self.mixed(cards)
    }

    /// Surprise me: at most two in a row and four in all from one kind.
    static func mixed(_ ranked: [Candidate]) -> [Candidate] {
        var remaining = ranked
        var deck: [Candidate] = []
        var counts: [PlaceCategory: Int] = [:]
        while deck.count < deckSize {
            let lastTwo = deck.suffix(maxInARow).map(\.category)
            let index = remaining.firstIndex { card in
                if counts[card.category, default: 0] >= maxPerCategory { return false }
                return !(lastTwo.count == maxInARow && lastTwo.allSatisfy { $0 == card.category })
            }
            guard let index else { break }
            let card = remaining.remove(at: index)
            counts[card.category, default: 0] += 1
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

    /// Loosens one thing at a time until there are enough cards. Never brings
    /// back a Never or breaks an age rule. Nil when it wouldn't add a card.
    public func widen(_ query: Query, never: Set<String> = [], recent: Set<String> = []) -> Widened? {
        func count(_ q: Query) -> Int { deck(q, never: never, recent: recent).count }
        let start = count(query)
        var next = query
        var changes: [String] = []
        let steps: [(inout Query) -> String?] = [
            { q in guard q.refine.maxDrive != nil else { return nil }; q.refine.maxDrive = nil; return "any drive time" },
            { q in
                guard q.refine.freeOnly || q.refine.indoorsOnly || q.refine.strollerOnly else { return nil }
                q.refine.freeOnly = false
                q.refine.indoorsOnly = false
                q.refine.strollerOnly = false
                return "Refine switches off"
            },
            { q in guard q.refine.homeBy != nil else { return nil }; q.refine.homeBy = nil; return "no home-by time" },
            { q in guard q.when != .week else { return nil }; q.when = .week; return "any day this week" },
            { q in guard q.what != .surprise else { return nil }; q.what = .surprise; return "any kind of place" },
        ]
        var best = start
        for step in steps where best < Self.fewCards {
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
}
