import FWKKit
import MapKit
import SwiftUI

/// Numbered pins for the stops, framed to fit them. From Mutual's plan map.
struct StopsMap: View {
    let places: [Place]

    private var spots: [GeoPoint] { places.compactMap(\.point) }

    private var region: MKCoordinateRegion {
        let lats = spots.map(\.lat), lons = spots.map(\.lon)
        let minLat = lats.min() ?? Town.all[0].point.lat, maxLat = lats.max() ?? minLat
        let minLon = lons.min() ?? Town.all[0].point.lon, maxLon = lons.max() ?? minLon
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(latitudeDelta: max(0.008, (maxLat - minLat) * 1.8),
                                   longitudeDelta: max(0.008, (maxLon - minLon) * 1.8)))
    }

    var body: some View {
        Map(position: .constant(.region(region)), interactionModes: []) {
            ForEach(Array(places.filter { $0.point != nil }.enumerated()), id: \.element.id) { index, place in
                Annotation(place.name, coordinate: CLLocationCoordinate2D(latitude: place.point?.lat ?? 0,
                                                                          longitude: place.point?.lon ?? 0),
                           anchor: .center) {
                    Text("\(index + 1)")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Theme.accentInk)
                        .frame(width: 26, height: 26)
                        .background(Theme.accent, in: Circle())
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                }
                .annotationTitles(.hidden)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Map of \(places.map(\.name).joined(separator: " and "))")
    }
}
