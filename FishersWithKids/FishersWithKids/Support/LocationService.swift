import CoreLocation
import FWKKit
import MapKit

/// One rough fix, asked for only when someone taps "Near me". When In Use only.
@MainActor
final class OneLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation?, Never>?
    private var attempt = 0

    var isRefused: Bool {
        let status = manager.authorizationStatus
        return status == .denied || status == .restricted
    }

    func current() async -> CLLocation? {
        guard !isRefused, waiting == nil else { return nil }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        attempt += 1
        let mine = attempt
        return await withCheckedContinuation { continuation in
            waiting = continuation
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(20))
                if self?.attempt == mine { self?.finish(nil) }
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        waiting?.resume(returning: location)
        waiting = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        case .denied, .restricted: finish(nil)
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        finish(locations.last)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }
}

enum ZipLookup {
    /// The ZIP's center: the website's list first, then Apple Maps. Nil when it
    /// isn't near Fishers.
    static func point(_ zip: String, known: [String: GeoPoint]) async -> GeoPoint? {
        if let point = known[zip] { return point }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "\(zip), Indiana"
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }
        let center = response.boundingRegion.center
        let point = GeoPoint(lat: center.latitude, lon: center.longitude)
        return point.miles(to: Town.all[0].point) < 60 ? point : nil
    }
}
