import Foundation

/// The part of the Indianapolis area you're in, and which stops are near
/// enough to listen for, so a much bigger tour stays quick.
public enum Areas {
    public struct Area: Equatable, Sendable {
        public let name: String
        public let center: GeoPoint
    }

    public static let all: [Area] = [
        Area(name: "Fishers", center: GeoPoint(lat: 39.956, lon: -86.013)),
        Area(name: "Geist", center: GeoPoint(lat: 39.920, lon: -85.940)),
        Area(name: "Carmel", center: GeoPoint(lat: 39.978, lon: -86.126)),
        Area(name: "Noblesville", center: GeoPoint(lat: 40.046, lon: -86.009)),
        Area(name: "Westfield", center: GeoPoint(lat: 40.043, lon: -86.127)),
        Area(name: "McCordsville", center: GeoPoint(lat: 39.908, lon: -85.923)),
        Area(name: "North Indianapolis", center: GeoPoint(lat: 39.875, lon: -86.130)),
    ]

    /// Farther than this from every area and the tour has nothing to name.
    public static let reach = 9_000.0
    /// Stops farther than this can't trigger, so they aren't checked.
    public static let listenRadius = 25_000.0

    public static func name(at point: GeoPoint) -> String? {
        let nearest = all.min { Geo.distance(point, $0.center) < Geo.distance(point, $1.center) }
        guard let nearest, Geo.distance(point, nearest.center) <= reach else { return nil }
        return nearest.name
    }

    public static func nearby(_ stops: [Stop], to point: GeoPoint) -> [Stop] {
        stops.filter { Geo.distance(point, $0.location) <= listenRadius }
    }
}
