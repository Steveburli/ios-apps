import XCTest
@testable import FWKKit

final class CatalogTests: XCTestCase {
    func testBundledSampleLoads() throws {
        let catalog = try FolderPlaceSource.bundled.load()
        XCTAssertTrue(catalog.isSample)
        XCTAssertGreaterThanOrEqual(catalog.places.count, 38)
        XCTAssertEqual(Set(catalog.places.map(\.category)), Set(PlaceCategory.allCases))
        XCTAssertFalse(catalog.trails.isEmpty)
        XCTAssertFalse(catalog.routes.isEmpty)
        let ids = Set(catalog.places.map(\.id))
        for p in catalog.places {
            XCTAssertLessThan(p.point.miles(to: Town.all[0].point), 15, p.id)
            XCTAssertLessThanOrEqual(p.videos.count, 3, p.id)
            XCTAssertTrue(p.pairsWellWith.allSatisfy(ids.contains), p.id)
            XCTAssertNotNil(p.hours, p.id)
        }
        XCTAssertTrue(catalog.places.contains { $0.ageBands.isEmpty })
    }

    func testSampleFillsADeckOnASaturdayAndInWinter() throws {
        let places = try FolderPlaceSource.bundled.load().places
        let q = query([.toddler, .grade])
        XCTAssertEqual(Ranker.deck(places, query: q, now: saturday).count, 12)
        XCTAssertEqual(Ranker.deck(places, query: q, now: date(2027, 1, 9, 9, 41), badWeather: true).count, 12)
    }

    func testMissingFieldsReadAsUnknown() throws {
        let json = #"{"id":"a","name":"A","category":"library","lat":39.9,"lon":-86}"#
        let p = try JSONDecoder().decode(Place.self, from: Data(json.utf8))
        XCTAssertNil(p.hours)
        XCTAssertEqual(p.cost, .unknown)
        XCTAssertEqual(p.ageBands, [])
    }

    func testMissingFolderThrows() {
        let source = FolderPlaceSource(root: URL(fileURLWithPath: "/nowhere"))
        XCTAssertThrowsError(try source.load())
    }
}
