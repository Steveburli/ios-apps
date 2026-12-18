import Foundation

/// A list of places you want to get to, imported from a deck file (made in the Mutual app, or by
/// hand). Fishers Guide keeps these on the phone and speaks a short alert when you drive near one.
///
/// The file is plain JSON (see "My List deck file" in FishersGuide/CLAUDE.md):
///
///     {"format": "mutual-deck", "version": 1, "title": "Weekend ideas",
///      "places": [{"name": "Holland Park", "note": "Try the splash pad",
///                  "lat": 39.9581, "lon": -86.0156, "address": "11830 Lantern Rd"}]}
///
/// Reading is forgiving: `title`/`name`, `note`/`notes`/`description`, `lat`/`latitude`,
/// `lon`/`lng`/`longitude`, and `cards` or `items` in place of `places` all work, and a
/// place may carry a nested `location` {lat, lon}. A place with no coordinates is kept with
/// `location == nil` so the app can look it up from its address.
public struct PlaceDeck: Codable, Equatable, Sendable {
    public struct Place: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var note: String
        public var address: String?
        public var location: GeoPoint?

        public init(id: String, name: String, note: String = "", address: String? = nil, location: GeoPoint? = nil) {
            self.id = id
            self.name = name
            self.note = note
            self.address = address
            self.location = location
        }
    }

    public var title: String
    public var places: [Place]

    public init(title: String, places: [Place]) {
        self.title = title
        self.places = places
    }

    public enum ReadError: Error, Equatable {
        case notADeck
        case noPlaces
    }

    /// Reads a deck file. Throws `notADeck` if it isn't JSON with a list of places, and
    /// `noPlaces` if none of the places has a name.
    public static func read(_ data: Data, fallbackTitle: String = "My list") throws -> PlaceDeck {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { throw ReadError.notADeck }
        let object: [String: Any]
        let rawPlaces: [Any]
        if let dict = root as? [String: Any] {
            object = dict
            guard let list = (dict["places"] ?? dict["cards"] ?? dict["items"]) as? [Any] else { throw ReadError.notADeck }
            rawPlaces = list
        } else if let list = root as? [Any] {
            object = [:]
            rawPlaces = list
        } else {
            throw ReadError.notADeck
        }

        let title = text(object["title"] ?? object["name"]) ?? fallbackTitle
        var places: [Place] = []
        var usedIDs = Set<String>()
        for (index, raw) in rawPlaces.enumerated() {
            guard let item = raw as? [String: Any],
                  let name = text(item["name"] ?? item["title"]) else { continue }
            let note = text(item["note"] ?? item["notes"] ?? item["description"]) ?? ""
            let address = text(item["address"])
            var point: GeoPoint?
            let nested = item["location"] as? [String: Any]
            if let lat = number(item["lat"] ?? item["latitude"] ?? nested?["lat"] ?? nested?["latitude"]),
               let lon = number(item["lon"] ?? item["lng"] ?? item["longitude"] ?? nested?["lon"] ?? nested?["lng"] ?? nested?["longitude"]),
               (-90...90).contains(lat), (-180...180).contains(lon), !(lat == 0 && lon == 0) {
                point = GeoPoint(lat: lat, lon: lon)
            }
            var id = text(item["id"]) ?? "\(index)-\(slug(name))"
            while usedIDs.contains(id) { id += "-2" }
            usedIDs.insert(id)
            places.append(Place(id: id, name: name, note: note, address: address, location: point))
        }
        guard !places.isEmpty else { throw ReadError.noPlaces }
        return PlaceDeck(title: title, places: places)
    }

    /// The story spoken for a place on your list: its name comes from the intro
    /// ("Coming up on your left: …"), then your note.
    public static func narration(for place: Place, deckTitle: String) -> String {
        let note = place.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = "From your list: \(deckTitle)."
        if note.isEmpty { return from }
        let ending = note.last.map { ".!?".contains($0) } == true ? "" : "."
        return "\(note)\(ending) \(from)"
    }

    /// Turns a place with a location into a stop the trigger engine can use.
    /// `radius` is how close (meters) you must be before its alert plays.
    public static func stop(for place: Place, deckID: String, deckTitle: String, radius: Double) -> Stop? {
        guard let location = place.location else { return nil }
        return Stop(id: "list:\(deckID):\(place.id)", title: place.name, subtitle: deckTitle,
                    category: .mylist, location: location, radius: radius,
                    narration: narration(for: place, deckTitle: deckTitle), address: place.address)
    }

    private static func text(_ value: Any?) -> String? {
        if let s = value as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private static func slug(_ s: String) -> String {
        let allowed = s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(allowed).split(separator: "-").joined(separator: "-")
    }
}
