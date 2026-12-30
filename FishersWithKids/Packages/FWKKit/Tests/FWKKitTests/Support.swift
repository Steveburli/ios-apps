import Foundation
import XCTest
@testable import FWKKit

/// Saturday June 13, 2026, 9:41 AM in Fishers.
let saturday = date(2026, 6, 13, 9, 41)

func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    LocalTime.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// A place right next to Fishers, open every day 9 to 8 unless changed.
func place(_ id: String, _ category: PlaceCategory = .playground, stars: Double = 4.5,
           ages: [AgeBand] = [.toddler, .preschool, .grade], lat: Double = 39.9568,
           open: String = "09:00", close: String = "20:00", confirmed: Bool = true,
           extra: [String: Any] = [:]) -> Place {
    var json: [String: Any] = [
        "id": id, "name": id, "category": category.rawValue, "lat": lat, "lon": -86.0134,
        "stars": stars, "age_bands": ages.map(\.rawValue), "cost": "free",
        "indoor_outdoor": "outdoor",
        "hours": ["confirmed": confirmed,
                  "days": Dictionary(uniqueKeysWithValues: WeeklyHours.dayKeys.map { ($0, [open, close]) })],
    ]
    json.merge(extra) { $1 }
    let data = try! JSONSerialization.data(withJSONObject: json)
    return try! JSONDecoder().decode(Place.self, from: data)
}

func query(_ who: Set<AgeBand> = [.toddler], what: What = .surprise, when: When = .today,
           refine: Refine = Refine()) -> Query {
    Query(who: who, what: what, when: when, origin: .fishers, refine: refine)
}
