import Foundation

/// The kids going. One band stands for one kid on screen.
public enum AgeBand: String, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    case baby, toddler, preschool
    case grade = "grade_school"
    case tween, teen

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

    public var youngest: Int {
        switch self {
        case .baby: return 0
        case .toddler: return 1
        case .preschool: return 3
        case .grade: return 6
        case .tween: return 11
        case .teen: return 13
        }
    }

    public var oldest: Int {
        switch self {
        case .baby: return 0
        case .toddler: return 2
        case .preschool: return 5
        case .grade: return 10
        case .tween: return 12
        case .teen: return 17
        }
    }

    public static func < (a: AgeBand, b: AgeBand) -> Bool { a.youngest < b.youngest }
}

public enum PlaceCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case playground
    case splashPad = "splash_pad"
    case indoorPlay = "indoor_play"
    case library, museum, farm
    case eatPlay = "eat_play"
    case treat

    public var id: Self { self }

    public var title: String {
        switch self {
        case .playground: return "Playground"
        case .splashPad: return "Splash pad"
        case .indoorPlay: return "Indoor play"
        case .library: return "Library"
        case .museum: return "Museum"
        case .farm: return "Farm"
        case .eatPlay: return "Eat & play"
        case .treat: return "Treat"
        }
    }

    /// "to a playground"
    public var phrase: String {
        switch self {
        case .playground: return "a playground"
        case .splashPad: return "a splash pad"
        case .indoorPlay: return "indoor play"
        case .library: return "a library"
        case .museum: return "a museum"
        case .farm: return "a farm"
        case .eatPlay: return "somewhere to eat and play"
        case .treat: return "a treat"
        }
    }

    public var symbol: String {
        switch self {
        case .playground: return "figure.play"
        case .splashPad: return "drop.fill"
        case .indoorPlay: return "house.fill"
        case .library: return "books.vertical.fill"
        case .museum: return "building.columns.fill"
        case .farm: return "pawprint.fill"
        case .eatPlay: return "fork.knife"
        case .treat: return "birthday.cake.fill"
        }
    }

    /// The five on the "What" screen after Surprise me. Other shows them all.
    public static let quick: [PlaceCategory] = [.playground, .indoorPlay, .library, .museum, .treat]

    public var isFood: Bool { self == .eatPlay || self == .treat }
}

public enum PlaceSetting: String, Codable, Sendable {
    case indoor, outdoor, both
}

public enum Cost: String, Codable, Sendable {
    case free
    case low = "$"
    case mid = "$$"
    case high = "$$$"
    case unknown

    public var label: String {
        switch self {
        case .free: return "Free"
        case .unknown: return "Cost not listed"
        default: return rawValue
        }
    }
}

/// Weekly opening hours. Keys are "mon" … "sun", values are ["09:00", "20:00"].
/// A day that's missing or empty is closed.
public struct WeeklyHours: Codable, Equatable, Sendable {
    public var days: [String: [String]]
    /// Months the place is open (1–12), for seasonal places. Empty means all year.
    public var months: [Int]
    /// Checked against the place's own listing.
    public var confirmed: Bool

    public init(days: [String: [String]], months: [Int] = [], confirmed: Bool = true) {
        self.days = days
        self.months = months
        self.confirmed = confirmed
    }

    enum CodingKeys: String, CodingKey { case days, months, confirmed }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        days = try box.decodeIfPresent([String: [String]].self, forKey: .days) ?? [:]
        months = try box.decodeIfPresent([Int].self, forKey: .months) ?? []
        confirmed = try box.decodeIfPresent(Bool.self, forKey: .confirmed) ?? false
    }

    public static let dayKeys = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
}

/// A rule the place states, like "children 6 and under only". It drops places;
/// `age_bands` only says who a place suits.
public struct AgeLimit: Codable, Equatable, Sendable {
    public var min: Int?
    public var max: Int?
    public var note: String?

    public init(min: Int? = nil, max: Int? = nil, note: String? = nil) {
        self.min = min
        self.max = max
        self.note = note
    }

    /// True when no kid in this band would be let in.
    public func excludes(_ band: AgeBand) -> Bool {
        if let min, band.oldest < min { return true }
        if let max, band.youngest > max { return true }
        return false
    }
}

public struct VideoLink: Codable, Equatable, Sendable, Identifiable {
    public var title: String
    public var creator: String
    public var url: String

    public var id: String { url }

    public init(title: String, creator: String, url: String) {
        self.title = title
        self.creator = creator
        self.url = url
    }
}

public struct Place: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var category: PlaceCategory
    public var lat: Double
    public var lon: Double
    public var address: String
    public var hours: WeeklyHours?
    public var cost: Cost
    public var costNote: String
    public var setting: PlaceSetting
    public var stars: Double
    public var ageBands: [AgeBand]
    public var ageHardLimit: AgeLimit?
    public var ageSource: String
    public var parking: String
    public var restrooms: String
    public var strollerFriendly: Bool
    public var parentTip: String
    public var pairsWellWith: [String]
    public var videos: [VideoLink]
    public var visitMinutes: Int
    public var photo: String?

    enum CodingKeys: String, CodingKey {
        case id, name, category, lat, lon, address, hours, cost, stars, parking, restrooms, videos, photo
        case costNote = "cost_note"
        case setting = "indoor_outdoor"
        case ageBands = "age_bands"
        case ageHardLimit = "age_hard_limit"
        case ageSource = "age_source"
        case strollerFriendly = "stroller_friendly"
        case parentTip = "parent_tip"
        case pairsWellWith = "pairs_well_with"
        case visitMinutes = "visit_minutes"
    }

    /// Only id, name, category, lat and lon are required. Anything else that's
    /// missing reads as unknown.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        category = try box.decode(PlaceCategory.self, forKey: .category)
        lat = try box.decode(Double.self, forKey: .lat)
        lon = try box.decode(Double.self, forKey: .lon)
        address = try box.decodeIfPresent(String.self, forKey: .address) ?? ""
        hours = try box.decodeIfPresent(WeeklyHours.self, forKey: .hours)
        cost = (try box.decodeIfPresent(String.self, forKey: .cost)).flatMap(Cost.init(rawValue:)) ?? .unknown
        costNote = try box.decodeIfPresent(String.self, forKey: .costNote) ?? ""
        setting = try box.decodeIfPresent(PlaceSetting.self, forKey: .setting) ?? .outdoor
        stars = try box.decodeIfPresent(Double.self, forKey: .stars) ?? 0
        ageBands = (try box.decodeIfPresent([String].self, forKey: .ageBands) ?? []).compactMap(AgeBand.init(rawValue:))
        ageHardLimit = try box.decodeIfPresent(AgeLimit.self, forKey: .ageHardLimit)
        ageSource = try box.decodeIfPresent(String.self, forKey: .ageSource) ?? ""
        parking = try box.decodeIfPresent(String.self, forKey: .parking) ?? ""
        restrooms = try box.decodeIfPresent(String.self, forKey: .restrooms) ?? ""
        strollerFriendly = try box.decodeIfPresent(Bool.self, forKey: .strollerFriendly) ?? false
        parentTip = try box.decodeIfPresent(String.self, forKey: .parentTip) ?? ""
        pairsWellWith = try box.decodeIfPresent([String].self, forKey: .pairsWellWith) ?? []
        videos = try box.decodeIfPresent([VideoLink].self, forKey: .videos) ?? []
        visitMinutes = try box.decodeIfPresent(Int.self, forKey: .visitMinutes) ?? 75
        photo = try box.decodeIfPresent(String.self, forKey: .photo)
    }

    public var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

public struct Trail: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var lat: Double
    public var lon: Double
    public var miles: Double?
    public var note: String?

    public var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

/// A ready-made half day: place ids in the order you'd visit them.
public struct OutingRoute: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var stops: [String]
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
        return 3958.8 * 2 * atan2(a.squareRoot(), (1 - a).squareRoot())
    }

    /// A rough suburban drive: roads run about 1.3 times the straight line, at
    /// 28 mph, plus 3 minutes to get in and out. Never less than 3 minutes.
    public func driveMinutes(to other: GeoPoint) -> Int {
        Int((miles(to: other) * 1.3 / 28 * 60 + 3).rounded())
    }
}
