import Foundation

// "Around me": the places around you, each at its real direction, for a
// passenger to glance at. Everything in between is left out.

public struct AroundPlace: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var kind: String
    public var lat: Double
    public var lon: Double
    /// A gold-star place from My List.
    public var isMine: Bool

    public init(id: String, name: String, kind: String, point: GeoPoint, isMine: Bool = false) {
        self.id = id
        self.name = name
        self.kind = kind
        self.lat = point.lat
        self.lon = point.lon
        self.isMine = isMine
    }

    public var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }

    private enum CodingKeys: String, CodingKey { case id, name, kind, lat, lon }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(String.self, forKey: .kind)
        lat = try c.decode(Double.self, forKey: .lat)
        lon = try c.decode(Double.self, forKey: .lon)
        isMine = false
    }

    /// The FishersWithKids places that ship with the app.
    public static func bundled() -> [AroundPlace] {
        guard let url = Bundle.module.url(forResource: "FWKPlaces", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([AroundPlace].self, from: data)) ?? []
    }
}

public struct AroundMark: Identifiable, Equatable, Sendable {
    public var place: AroundPlace
    /// Meters.
    public var distance: Double
    /// Degrees clockwise from the way you're heading, in -180...180.
    public var angle: Double

    public var id: String { place.id }
    /// Off to the back: you've gone past it.
    public var isBehind: Bool { abs(angle) > 110 }
}

public enum Around {
    public static let metersPerMile = 1609.344

    /// The places within `range` meters, nearest first, at most `limit`.
    /// My List places are kept first; other kinds in `hidden` are left out.
    public static func marks(places: [AroundPlace], from here: GeoPoint, heading: Double,
                             range: Double, hidden: Set<String> = [], limit: Int = 12) -> [AroundMark] {
        let all = places.compactMap { place -> AroundMark? in
            if !place.isMine && hidden.contains(place.kind) { return nil }
            let distance = Geo.distance(here, place.point)
            guard distance <= range else { return nil }
            var angle = (Geo.bearing(from: here, to: place.point) - heading).truncatingRemainder(dividingBy: 360)
            if angle > 180 { angle -= 360 }
            if angle < -180 { angle += 360 }
            return AroundMark(place: place, distance: distance, angle: angle)
        }
        // Yours first, then ahead before behind, then nearest.
        let sorted = all.sorted { a, b in
            if a.place.isMine != b.place.isMine { return a.place.isMine }
            if a.isBehind != b.isBehind { return b.isBehind }
            return a.distance < b.distance
        }
        return Array(sorted.prefix(limit)).sorted { $0.distance < $1.distance }
    }

    public static func distanceLabel(_ meters: Double) -> String {
        let miles = meters / metersPerMile
        if miles < 0.2 { return "here" }
        return miles < 10 ? String(format: "%.1f mi", miles) : "\(Int(miles.rounded())) mi"
    }

    /// The nearest place straight ahead that hasn't been said yet.
    public static func nextAhead(_ marks: [AroundMark], said: Set<String>) -> AroundMark? {
        marks.first { abs($0.angle) <= 20 && $0.distance > 300 && !said.contains($0.id) }
    }

    public static func sentence(_ mark: AroundMark) -> String {
        let miles = mark.distance / metersPerMile
        let far: String
        if miles < 0.75 {
            far = "less than a mile"
        } else {
            let whole = Int(miles.rounded())
            far = whole == 1 ? "about a mile" : "about \(whole) miles"
        }
        return "\(mark.place.name) is \(far) ahead."
    }
}
