import Foundation

/// The "mutual-deck" file that Share deck writes and Fishers Guide's
/// "Import My List" reads. The format is written down in
/// FishersGuide/CLAUDE.md ("My List deck file"); Fishers Guide's reader is
/// GuideKit's `PlaceDeck`, so change both together.
public struct DeckFile: Codable, Equatable, Sendable {
    public struct Place: Codable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var note: String
        public var address: String?
        public var lat: Double?
        public var lon: Double?

        public init(id: String, name: String, note: String = "", address: String? = nil,
                    lat: Double? = nil, lon: Double? = nil) {
            self.id = id
            self.name = name
            self.note = note
            self.address = address
            self.lat = lat
            self.lon = lon
        }

        public var hasLocation: Bool { lat != nil && lon != nil }

        /// What to search a map for when the place has no location yet.
        public var searchText: String {
            address.map { name + ", " + $0 } ?? name
        }
    }

    public var format = "mutual-deck"
    public var version = 1
    public var title: String
    public var places: [Place]

    public init(title: String, cards: [Card]) {
        self.title = title
        self.places = cards.map(DeckFile.place)
    }

    /// Whether this kind of deck holds places worth looking up on a map.
    public static func isAboutPlaces(_ kind: DeckKind) -> Bool {
        switch kind {
        case .movies, .recipes, .household, .purchases: return false
        case .dates, .restaurants, .travel, .outings, .other: return true
        }
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// The deck's title as a file name.
    public var fileName: String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r")
        let clean = title.components(separatedBy: bad).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        return (clean.isEmpty ? "Mutual deck" : String(clean.prefix(60))) + ".json"
    }

    /// One card as a place: its name, a short note, and where it is when the
    /// card already knows (a plan's stop, or an Apple Maps link).
    static func place(_ card: Card) -> Place {
        var place = Place(id: card.id, name: card.title, note: note(card), address: address(card.details))
        if let stop = card.plan?.stops.first(where: { $0.hasLocation }) {
            place.lat = stop.latitude
            place.lon = stop.longitude
            if place.address == nil, !stop.address.isEmpty { place.address = stop.address }
        } else if let point = mapPoint(card.link) {
            place.lat = point.lat
            place.lon = point.lon
        }
        return place
    }

    /// The first line of the card's details (else its quick facts), kept short
    /// because Fishers Guide reads it aloud.
    static func note(_ card: Card) -> String {
        let line = card.details.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("Address:") && $0 != "Found on Apple Maps near you." }
        let text = line ?? card.subtitle
        guard text.count > 200 else { return text }
        return String(text.prefix(199)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func address(_ details: String) -> String? {
        let line = details.components(separatedBy: .newlines).first { $0.hasPrefix("Address:") }
        let text = line?.dropFirst("Address:".count).trimmingCharacters(in: .whitespaces) ?? ""
        return text.isEmpty ? nil : text
    }

    /// The `ll=lat,lon` of an Apple Maps link.
    static func mapPoint(_ link: String) -> (lat: Double, lon: Double)? {
        guard let parts = URLComponents(string: link), parts.host == "maps.apple.com",
              let value = parts.queryItems?.first(where: { $0.name == "ll" })?.value else { return nil }
        let numbers = value.split(separator: ",").compactMap { Double($0) }
        guard numbers.count == 2, (-90...90).contains(numbers[0]), (-180...180).contains(numbers[1]) else { return nil }
        return (numbers[0], numbers[1])
    }
}
