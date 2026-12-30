import FWKKit
import MapKit
import SwiftUI

/// Tap the map to choose where the drive starts.
struct MapPickView: View {
    @Environment(\.dismiss) private var dismiss
    let onPick: (GeoPoint) -> Void
    @State private var chosen: CLLocationCoordinate2D?
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: Town.all[0].point.lat, longitude: Town.all[0].point.lon),
        span: MKCoordinateSpan(latitudeDelta: 0.16, longitudeDelta: 0.16)))

    var body: some View {
        NavigationStack {
            MapReader { proxy in
                Map(position: $position) {
                    if let chosen {
                        Marker("Start here", coordinate: chosen)
                    }
                }
                .onTapGesture { point in
                    chosen = proxy.convert(point, from: .local)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(chosen == nil ? "Tap the map" : "Start from here") {
                    if let chosen {
                        onPick(GeoPoint(lat: chosen.latitude, lon: chosen.longitude))
                        dismiss()
                    }
                }
                .buttonStyle(BigButtonStyle(primary: true))
                .disabled(chosen == nil)
                .padding(16)
                .background(Theme.bg)
            }
            .navigationTitle("Pick on a map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
