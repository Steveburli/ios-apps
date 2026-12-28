import XCTest
@testable import GuideKit

final class AroundTests: XCTestCase {
    private let here = GeoPoint(lat: 39.956, lon: -86.013)

    private func place(_ id: String, north: Double, east: Double, kind: String = "Playground") -> AroundPlace {
        AroundPlace(id: id, name: id, kind: kind, point: GeoPoint(lat: 39.956 + north, lon: -86.013 + east))
    }

    func testAnglesTurnWithYourHeading() {
        let marks = Around.marks(places: [place("north", north: 0.02, east: 0)], from: here, heading: 90, range: 10_000)
        XCTAssertEqual(marks.first?.angle ?? 0, -90, accuracy: 1)
    }

    func testRangeAndHiddenKinds() {
        let places = [place("near", north: 0.01, east: 0), place("far", north: 1, east: 0),
                      place("museum", north: 0.01, east: 0.01, kind: "Museum")]
        let marks = Around.marks(places: places, from: here, heading: 0, range: 5_000, hidden: ["Museum"])
        XCTAssertEqual(marks.map(\.id), ["near"])
    }

    func testSaysOnlyPlacesAheadOnce() {
        let marks = Around.marks(places: [place("behind", north: -0.02, east: 0), place("ahead", north: 0.07, east: 0)],
                                 from: here, heading: 0, range: 20_000)
        let next = Around.nextAhead(marks, said: [])
        XCTAssertEqual(next?.id, "ahead")
        XCTAssertNil(Around.nextAhead(marks, said: ["ahead"]))
        XCTAssertEqual(next.map(Around.sentence), "ahead is about 5 miles ahead.")
    }

    func testBundledPlacesLoad() {
        XCTAssertGreaterThan(AroundPlace.bundled().count, 100)
    }
}
