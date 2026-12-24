import XCTest
@testable import GuideKit

final class AreasTests: XCTestCase {
    func testNamesTheNearestArea() {
        XCTAssertEqual(Areas.name(at: GeoPoint(lat: 39.977, lon: -86.12)), "Carmel")
        XCTAssertNil(Areas.name(at: GeoPoint(lat: 41.88, lon: -87.63)))
    }

    func testFarStopsAreNotChecked() throws {
        let tour = try Tour.bundledFishers()
        XCTAssertFalse(Areas.nearby(tour.stops, to: GeoPoint(lat: 39.956, lon: -86.013)).isEmpty)
        XCTAssertTrue(Areas.nearby(tour.stops, to: GeoPoint(lat: 41.88, lon: -87.63)).isEmpty)
    }
}
