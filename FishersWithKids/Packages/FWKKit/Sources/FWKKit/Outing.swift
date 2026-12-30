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

public enum Outing {
    /// Whether the trip runs into a usual nap. Nil when no kid naps.
    public static func napVerdict(_ plan: VisitPlan, kids: Set<AgeBand>) -> String? {
        guard kids.contains(.baby) || kids.contains(.toddler) else { return nil }
        let calendar = LocalTime.calendar
        let midnight = calendar.startOfDay(for: plan.leaveBy)
        var naps = [(13 * 60, 15 * 60, "afternoon nap (1–3 PM)")]
        if kids.contains(.baby) { naps.insert((9 * 60 + 30, 10 * 60 + 30, "morning nap (9:30–10:30)"), at: 0) }
        let start = plan.leaveBy.timeIntervalSince(midnight) / 60
        let end = plan.home.timeIntervalSince(midnight) / 60
        for (from, to, name) in naps where start < Double(to) && end > Double(from) {
            return "Overlaps the \(name)"
        }
        return end <= Double(13 * 60) ? "Home before the afternoon nap" : "Clear of nap time"
    }

    public static func weatherTag(_ setting: PlaceSetting) -> String {
        switch setting {
        case .indoor: return "Any weather"
        case .outdoor: return "Needs a dry day"
        case .both: return "Indoor and outdoor"
        }
    }

    /// Places to add for a half day, best first: the pairs listed for this
    /// place, then route neighbors, then treats and meals close by. Only ones
    /// open when you'd leave this place, and allowed by age rules and Never.
    public static func halfDayOptions(after place: Place, leaving: Date, kids: Set<AgeBand>,
                                      catalog: Catalog, never: Set<String>) -> [Place] {
        var ids = place.pairsWellWith
        for route in catalog.routes where route.stops.contains(place.id) {
            ids += route.stops
        }
        ids += nearbyFood(to: place, catalog: catalog).map(\.id)
        var seen: Set<String> = [place.id]
        return ids.compactMap { id -> Place? in
            guard seen.insert(id).inserted, !never.contains(id), let other = catalog.place(id) else { return nil }
            if let limit = other.ageHardLimit, kids.contains(where: limit.excludes) { return nil }
            if let hours = other.hours, !hours.days.isEmpty {
                let arrive = leaving.addingTimeInterval(Double(place.point.driveMinutes(to: other.point) * 60))
                guard let day = OpenHours.interval(hours, on: arrive), arrive >= day.open,
                      day.close.timeIntervalSince(arrive) >= 20 * 60 else { return nil }
            }
            return other
        }
    }

    /// Treats and meals within a 10-minute drive, closest first.
    public static func nearbyFood(to place: Place, catalog: Catalog) -> [Place] {
        catalog.places
            .filter { $0.category.isFood && $0.id != place.id && place.point.driveMinutes(to: $0.point) <= 10 }
            .sorted { place.point.miles(to: $0.point) < place.point.miles(to: $1.point) }
    }

    public static func nearbyTrails(to place: Place, catalog: Catalog) -> [Trail] {
        catalog.trails.filter { place.point.miles(to: $0.point) <= 2 }
    }

    /// The plan as text, for Share and the calendar note.
    public static func shareText(place: Place, plan: VisitPlan, second: Place?, origin: Origin) -> String {
        var lines = [
            "\(place.name), \(LocalTime.text(plan.arrive, "EEEE, MMM d"))",
            "Leave by \(LocalTime.clock(plan.leaveBy)) from \(origin.phrase)",
            "Arrive \(LocalTime.clock(plan.arrive))",
        ]
        if !place.address.isEmpty { lines.append(place.address) }
        if !place.parking.isEmpty { lines.append("Parking: \(place.parking)") }
        if let second { lines.append("Then: \(second.name)") }
        lines.append("Head home about \(LocalTime.clock(end(plan, place: place, second: second)))")
        return lines.joined(separator: "\n")
    }

    /// When you'd head home, counting the second stop.
    public static func end(_ plan: VisitPlan, place: Place, second: Place?) -> Date {
        guard let second else { return plan.leavePlace }
        let drive = place.point.driveMinutes(to: second.point)
        let stay = min(second.visitMinutes, 60)
        return plan.leavePlace.addingTimeInterval(Double((drive + stay) * 60))
    }
}
