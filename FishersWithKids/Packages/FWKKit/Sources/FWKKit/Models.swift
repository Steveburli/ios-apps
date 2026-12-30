import Foundation

/// The kids going, with the site's one-letter codes. One band stands for one kid on screen.
public enum AgeBand: String, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    case baby = "b", toddler = "t", preschool = "p", grade = "g", tween = "w", teen = "n"

    public var id: Self { self }

    public var title: String {
        switch self {
        case .baby: return "Baby"
        case .toddler: return "Toddler"
        case .preschool: return "Preschool"
        case .grade: return "Grade school"
        case .tween: return "Tween"
        case .teen: return "Teen"
        }
    }

    public var ages: String {
        switch self {
        case .baby: return "under 1"
        case .toddler: return "1–2"
        case .preschool: return "3–5"
        case .grade: return "6–10"
        case .tween: return "11–12"
        case .teen: return "13–17"
        }
    }

    /// The word used in the sentence: "my toddler and grade-schooler".
    public var noun: String {
        switch self {
        case .baby: return "baby"
        case .toddler: return "toddler"
        case .preschool: return "preschooler"
        case .grade: return "grade-schooler"
        case .tween: return "tween"
        case .teen: return "teen"
        }
    }

    /// Age in years: from, up to but not including.
    var range: (from: Int, to: Int) {
        switch self {
        case .baby: return (0, 1)
        case .toddler: return (1, 3)
        case .preschool: return (3, 6)
        case .grade: return (6, 11)
        case .tween: return (11, 13)
        case .teen: return (13, 18)
        }
    }

    public static func < (a: AgeBand, b: AgeBand) -> Bool { a.range.from < b.range.from }
}

/// A kind of outing. The list and the labels come from the site's data.
public struct PlaceCategory: Hashable, Codable, Sendable, Identifiable {
    public let id: String

    public init(_ id: String) { self.id = id }

    public init(from decoder: Decoder) throws {
        id = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(id)
    }

    public static let playgrounds = PlaceCategory("playgrounds")
    public static let splashPads = PlaceCategory("splash-pads")
    public static let indoorPlay = PlaceCategory("indoor-playgrounds")
    public static let eatPlay = PlaceCategory("eat-where-they-can-play")
    public static let treat = PlaceCategory("get-a-treat")
    public static let library = PlaceCategory("library")
    public static let museum = PlaceCategory("museum-history")
    public static let camp = PlaceCategory("camp")
    public static let worship = PlaceCategory("worship")

    /// More of a search than an outing: nearest first, no half day, no Nap Math.
    public var isSearch: Bool {
        ["daycare-preschool", "drop-off-childcare", "classes", "kids-haircut", "worship", "volunteer-together"].contains(id)
    }

    public var isFood: Bool { self == .eatPlay || self == .treat }

    /// The homepage's "More" list, in its groups.
    public static let groups: [(title: String, categories: [PlaceCategory])] = [
        ("Eat and treats", ["eat-where-they-can-play", "get-a-treat", "brewery-winery", "farmers-market"]),
        ("Play", ["playgrounds", "splash-pads", "indoor-playgrounds", "swim", "jump-and-climb", "arcade-fun-center",
                  "mini-golf-go-karts", "skate", "sledding"]),
        ("Outdoors and nature", ["nature-walk", "ride-bikes", "fishing", "camp", "farm-orchard-animals"]),
        ("Learn and explore", ["library", "museum-history", "kids-book-toy-store"]),
        ("Sports", ["watch-a-game"]),
        ("Classes", ["classes"]),
        ("Arts and shows", ["kids-show", "make-something"]),
        ("Faith and community", ["worship", "volunteer-together"]),
        ("Health and care", ["drop-off-childcare", "daycare-preschool", "kids-haircut"]),
    ].map { ($0.0, $0.1.map(PlaceCategory.init)) }
}

/// Text that the data gives as a line, a list, or a few named lines.
public struct LooseText: Decodable, Equatable, Sendable {
    public let lines: [String]

    public var text: String { lines.joined(separator: "; ") }

    public init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let one = try? box.decode(String.self) {
            lines = one.isEmpty ? [] : [one]
        } else if let list = try? box.decode([LooseText].self) {
            lines = list.flatMap(\.lines)
        } else if let named = try? box.decode([String: LooseText].self) {
            lines = named.keys.sorted().flatMap { named[$0]?.lines ?? [] }
        } else {
            lines = []
        }
    }
}

public struct VideoLink: Decodable, Equatable, Sendable, Identifiable {
    public let url: String
    public let takeaway: String?
    public let by: String?

    public var id: String { url }

    /// Only https links are shown. They open outside the app.
    public var link: URL? {
        guard let link = URL(string: url), link.scheme == "https" else { return nil }
        return link
    }

    public var platform: String {
        if url.contains("tiktok.com") { return "TikTok" }
        if url.contains("instagram.com") { return "Instagram" }
        if url.contains("youtu") { return "YouTube" }
        if url.contains("facebook.com") { return "Facebook" }
        return "the web"
    }
}

/// The parent notes on a place, when there are any.
public struct PlaceCard: Decodable, Equatable, Sendable {
    public struct Verdict: Decodable, Equatable, Sendable {
        public let stars: Double?
        public let take: String?
    }

    public struct Point: Decodable, Equatable, Sendable {
        public let text: String?
    }

    public struct Practical: Decodable, Equatable, Sendable {
        public let before: [String: LooseText]?

        enum CodingKeys: String, CodingKey { case before = "before_you_go" }
    }

    public let verdict: Verdict?
    public let loves: [Point]?
    public let practical: Practical?
    public let videos: [VideoLink]?
}

public struct Place: Decodable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let cats: [String]
    public let address: String?
    public let city: String?
    public let zip: String?
    public let lat: Double?
    public let lon: Double?
    public let website: String?
    /// Posted hours as words. Whether it's open comes from the island twin in `hours.json`.
    public let hours: String?
    public let costText: String?
    public let features: [String]?
    public let stars: Double?
    public let confidence: String?
    public let island: String?
    /// The slug of this place's twin among the island's own places.
    public let ref: String?
    public let labels: [String]?
    public let ageBands: String?
    public let ageHardLimit: Bool?
    public let ageZones: String?
    public let ageSource: String?
    public let tags: [String]?
    public let on: [String]?
    public let catOn: [String: String]?
    public let drive: Int?
    public let videos: [VideoLink]?
    public let card: PlaceCard?
    public let worship: Faith?

    public struct Faith: Decodable, Equatable, Sendable {
        public let tradition: String?
        public let languages: [String]?

        enum CodingKeys: String, CodingKey {
            case tradition = "o"
            case languages = "l"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, name, cats, address, city, zip, lat, lon, website, hours, features, stars, confidence, island, ref
        case labels, on, catOn, drive, videos, card
        case costText = "cost"
        case ageBands = "age_bands"
        case ageHardLimit = "age_hard_limit"
        case ageZones = "age_zones"
        case ageSource = "age_source"
        case tags = "tg"
        case worship = "wf"
    }

    public var point: GeoPoint? {
        guard let lat, let lon else { return nil }
        return GeoPoint(lat: lat, lon: lon)
    }

    public func has(_ tag: String) -> Bool { tags?.contains(tag) ?? false }

    public func suits(_ band: AgeBand) -> Bool { ageBands?.contains(band.rawValue) ?? false }

    /// "Free", the listed price (shortened), or "Cost not listed".
    public var costLabel: String {
        let cost = costText ?? ""
        if cost.isEmpty { return "Cost not listed" }
        if cost.lowercased().hasPrefix("free") && !cost.lowercased().hasPrefix("freez") { return "Free" }
        if cost.count <= 36 { return cost }
        var cut = String(cost.prefix(34))
        if let space = cut.lastIndex(of: " ") { cut = String(cut[..<space]) }
        return cut + "…"
    }

    public var starCount: Int {
        let value = card?.verdict?.stars ?? stars ?? 0
        return Int(value.rounded())
    }

    public var parentTip: String? { card?.loves?.first?.text }

    public var clips: [VideoLink] {
        Array((videos ?? card?.videos ?? []).filter { $0.link != nil }.prefix(3))
    }

    public func practical(_ key: String) -> String? {
        let text = card?.practical?.before?[key]?.text ?? ""
        return text.isEmpty ? nil : text
    }

    public var fullAddress: String {
        [address, city, zip].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The page to share.
    public var webPage: URL {
        let base = "https://fisherswithkids.com/"
        if let ref, let url = URL(string: base + "place/" + ref + "/") { return url }
        return URL(string: base + "?kids=" + (cats.first ?? "1")) ?? URL(string: base)!
    }
}

public struct GeoPoint: Codable, Equatable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }

    public func miles(to other: GeoPoint) -> Double {
        let rad = Double.pi / 180
        let dLat = (other.lat - lat) * rad
        let dLon = (other.lon - lon) * rad
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat * rad) * cos(other.lat * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * 3958.8 * asin(a.squareRoot())
    }

    /// The site's estimate, fitted to real drive times: usually within about 2 minutes.
    public func driveMinutes(to other: GeoPoint) -> Int {
        max(3, Int((4.1 * pow(miles(to: other), 0.75)).rounded()))
    }
}

public struct Trail: Decodable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// Lines of [lon, lat] pairs.
    public let lines: [[[Double]]]

    public func miles(from point: GeoPoint) -> Double {
        var best = Double.infinity
        for line in lines {
            for pair in line where pair.count >= 2 {
                best = min(best, point.miles(to: GeoPoint(lat: pair[1], lon: pair[0])))
            }
        }
        return best
    }
}

/// A walking route from the site's routes page.
public struct WalkRoute: Decodable, Equatable, Sendable, Identifiable {
    public struct Stop: Decodable, Equatable, Sendable {
        public let name: String
        public let id: String?
        public let ids: [String]?

        var placeIDs: [String] { ids ?? id.map { [$0] } ?? [] }
    }

    public struct Source: Decodable, Equatable, Sendable {
        public let credit: String?
        public let link: String?
    }

    public let id: String
    public let title: String
    public let ours: Bool?
    public let distance: String?
    public let stroller: LooseText?
    public let stops: [Stop]
    public let sources: [Source]?

    public func stops(at place: String) -> Bool {
        stops.contains { $0.placeIDs.contains(place) }
    }

    public var credit: String {
        if ours == true { return "FishersWithKids route" }
        let names = (sources ?? []).compactMap(\.credit)
        return names.isEmpty ? "" : "From " + names.joined(separator: "; ")
    }
}

/// "Pairs well with": a stop next to this place on a walking route.
public struct Pairing: Decodable, Equatable, Sendable {
    public let name: String
    public let title: String
}
