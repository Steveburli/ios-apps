import Foundation

public enum CatalogError: Error, Equatable {
    case missing(String)
    case unreadable(String)
}

/// An island place, only as far as "open then" needs it.
public struct Twin: Decodable, Equatable, Sendable {
    public let category: String
    public let openSeason: String
    public let closedUntil: String

    enum CodingKeys: String, CodingKey {
        case category
        case openSeason = "open_season"
        case closedUntil = "closed_until"
    }
}

/// Everything the app knows about places. Reads the site's own files, taking a
/// downloaded copy from `updates` over the bundled one.
public struct Catalog: Sendable {
    public struct Index: Decodable, Sendable {
        public let built: String
        public let categories: [String: String]
    }

    public let index: Index
    public let switches: [String: Bool]
    public let hours: HoursBook
    public let twins: [String: Twin]
    public let trails: [Trail]
    public let routes: [WalkRoute]
    public let pairs: [String: [Pairing]]
    public let zips: [String: GeoPoint]
    private let byCategory: [String: [Place]]
    private let byID: [String: Place]

    private struct PlaceFile: Decodable { let places: [Place] }
    private struct SwitchFile: Decodable {
        struct Switch: Decodable { let on: Bool }
        let switches: [String: Switch]
    }
    private struct RouteFile: Decodable { let routes: [WalkRoute] }
    private struct TrailFile: Decodable { let trails: [Trail] }

    public static var bundledRoot: URL {
        Bundle.module.url(forResource: "data", withExtension: nil)
            ?? Bundle.module.bundleURL.appendingPathComponent("data", isDirectory: true)
    }

    /// The bundled copy, with any downloaded files over it. A download that
    /// can't be read is ignored rather than breaking the app.
    public static func load(updates: URL? = nil) throws -> Catalog {
        if let updates, let catalog = try? Catalog(root: bundledRoot, updates: updates) { return catalog }
        return try Catalog(root: bundledRoot, updates: nil)
    }

    public init(root: URL, updates: URL?) throws {
        func data(_ path: String) -> Data? {
            if let updates, let data = try? Data(contentsOf: updates.appendingPathComponent(path)) { return data }
            return try? Data(contentsOf: root.appendingPathComponent(path))
        }
        func read<T: Decodable>(_ type: T.Type, _ path: String) throws -> T? {
            guard let data = data(path) else { return nil }
            do {
                return try JSONDecoder().decode(type, from: data)
            } catch {
                throw CatalogError.unreadable("\(path): \(error)")
            }
        }
        guard let index = try read(Index.self, "kids/index.json") else { throw CatalogError.missing("kids/index.json") }
        self.index = index
        switches = (try read(SwitchFile.self, "kids-switches.json"))?.switches.mapValues(\.on) ?? [:]
        hours = try read(HoursBook.self, "hours.json") ?? HoursBook(parks: [], places: [:])
        twins = try read([String: Twin].self, "twins.json") ?? [:]
        trails = (try read(TrailFile.self, "routes/trails.json"))?.trails ?? []
        routes = (try read(RouteFile.self, "routes/routes.json"))?.routes ?? []
        pairs = try read([String: [Pairing]].self, "routes/pairs.json") ?? [:]

        var zips: [String: GeoPoint] = [:]
        for line in String(decoding: data("zips-in.txt") ?? Data(), as: UTF8.self).split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ",")
            if parts.count == 3, let lat = Double(parts[1]), let lon = Double(parts[2]) {
                zips[String(parts[0])] = GeoPoint(lat: lat, lon: lon)
            }
        }
        self.zips = zips

        var byCategory: [String: [Place]] = [:]
        var byID: [String: Place] = [:]
        for category in index.categories.keys.sorted() {
            guard let file = try read(PlaceFile.self, "kids/\(category).json") else {
                throw CatalogError.missing("kids/\(category).json")
            }
            var list = file.places
            if category == PlaceCategory.camp.id {
                list += (try read(PlaceFile.self, "kids/indy/camp.json"))?.places ?? []
            }
            byCategory[category] = list
            for place in list where byID[place.id] == nil { byID[place.id] = place }
        }
        self.byCategory = byCategory
        self.byID = byID
    }

    public func place(_ id: String) -> Place? { byID[id] }

    /// "To a playground".
    public func label(_ category: PlaceCategory) -> String {
        index.categories[category.id] ?? category.id
    }

    /// The places of one kind that the site would show.
    public func places(in category: PlaceCategory) -> [Place] {
        func isOn(_ name: String) -> Bool { switches[name] ?? false }
        return (byCategory[category.id] ?? []).filter { place in
            let islandOK = category == .camp
                ? ["fishers", "indy", "none"].contains(place.island ?? "")
                : place.island == "fishers"
            guard islandOK, (place.on ?? []).allSatisfy(isOn) else { return false }
            if let needed = place.catOn?[category.id], !isOn(needed) { return false }
            return true
        }
    }

    public struct Faiths: Equatable, Sendable {
        public struct Row: Equatable, Sendable, Identifiable {
            /// "" for all, a tradition, or "lang:" and a language.
            public let id: String
            public let title: String
            public let count: Int
        }
        public let main: [Row]
        public let other: [Row]
    }

    private static let traditions = [
        "Nondenominational / Evangelical", "Christian Church / Church of Christ", "Baptist", "Methodist",
        "Presbyterian & Reformed", "Pentecostal / Charismatic", "Wesleyan, Nazarene & Church of God", "Lutheran",
        "Catholic", "Episcopal & Anglican", "Latter-day Saints", "Quaker, Mennonite & Brethren", "Orthodox",
        "Seventh-day Adventist", "Jehovah’s Witnesses", "United Church of Christ", "Other Christian", "Jewish",
        "Muslim", "Unitarian Universalist", "Buddhist", "Sikh", "Hindu", "Baha’i", "Meditation groups", "Other faiths",
    ]

    public func faiths() -> Faiths {
        let all = places(in: .worship)
        var traditions: [String: Int] = [:]
        var languages: [String: Int] = [:]
        for place in all {
            if let name = place.worship?.tradition { traditions[name, default: 0] += 1 }
            for language in place.worship?.languages ?? [] { languages[language, default: 0] += 1 }
        }
        let main = [Faiths.Row(id: "", title: "All places of worship", count: all.count)]
            + Self.traditions.compactMap { name in traditions[name].map { Faiths.Row(id: name, title: name, count: $0) } }
        let other = languages.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { Faiths.Row(id: "lang:" + $0.key, title: $0.key, count: $0.value) }
        return Faiths(main: main, other: other)
    }

    /// The newest data's date, "2026-12-30".
    public var built: String { index.built }
}
