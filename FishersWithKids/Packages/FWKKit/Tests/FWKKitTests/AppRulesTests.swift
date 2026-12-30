import XCTest
@testable import FWKKit

final class AppRulesTests: XCTestCase {
    var catalog: Catalog!
    let now = LocalTime.date(Day(2026, 6, 13), minute: 9 * 60 + 41)

    override func setUpWithError() throws {
        catalog = try Catalog.load()
    }

    func testBundledDataLoadsForEveryCategoryOnTheHomepage() {
        for group in PlaceCategory.groups {
            for category in group.categories {
                XCTAssertNotNil(catalog.index.categories[category.id], category.id)
            }
        }
        XCTAssertFalse(catalog.places(in: .playgrounds).isEmpty)
        XCTAssertFalse(catalog.zips.isEmpty)
        XCTAssertNotNil(catalog.zips["46038"])
    }

    func testSentenceReadsInOrder() {
        let query = Query(who: [.toddler, .grade], what: .category(.playgrounds), when: .weekend)
        XCTAssertEqual(Sentence.text(query, labels: catalog.index.categories),
                       "I want to take my toddler and grade-schooler to a playground this weekend starting from Fishers")
    }

    func testSkippingWhoSaysMyKids() {
        XCTAssertEqual(Sentence.whoPhrase([]), "kids")
    }

    func testFarAwayStartPlansFromTheEdge() {
        let origin = Origin(kind: .nearMe, label: "Near me", point: GeoPoint(lat: 41.88, lon: -87.63))
        XCTAssertTrue(origin.outside)
        XCTAssertEqual(origin.point.lat, 40.13, accuracy: 0.0001)
    }

    func testWidenAddsCardsWhenThereAreFew() throws {
        let engine = Engine(catalog: catalog, now: now)
        let query = Query(who: [.toddler], what: .category(.playgrounds), when: .today,
                          refine: Refine(maxDrive: 1))
        XCTAssertLessThan(engine.deck(query).count, Engine.fewCards)
        let widened = try XCTUnwrap(engine.widen(query))
        XCTAssertGreaterThan(widened.count, engine.deck(query).count)
        XCTAssertNil(widened.query.refine.maxDrive)
    }

    func testHalfDayStopsAreFoodNearby() throws {
        let engine = Engine(catalog: catalog, now: now)
        let query = Query(who: [.preschool], what: .category(.playgrounds), when: .today)
        let card = try XCTUnwrap(engine.deck(query).first)
        let stops = Outing.halfDayOptions(after: card, query: query, engine: engine, never: [])
        XCTAssertTrue(stops.allSatisfy { $0.drive <= 10 && $0.category.isFood })
    }

    func testVisitTimesRunInOrder() throws {
        let engine = Engine(catalog: catalog, now: now)
        for when in [When.rightNow, .today, .tomorrow, .weekend, .week] {
            let query = Query(who: [.grade], when: when)
            for card in engine.deck(query) {
                let plan = Outing.visit(card, query: query, engine: engine)
                XCTAssertLessThanOrEqual(plan.leaveBy, plan.arrive, card.id)
                XCTAssertLessThanOrEqual(plan.arrive, plan.leavePlace, card.id)
                XCTAssertLessThanOrEqual(plan.leavePlace, plan.home, card.id)
            }
        }
    }

    func testDownloadedDataReplacesBundledOnlyWhenItLoads() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("data")
        defer { try? FileManager.default.removeItem(at: root) }
        let bundled = Catalog.bundledRoot
        let base = try JSONDecoder().decode(DataVersion.self, from: Data(contentsOf: bundled.appendingPathComponent("version.json")))

        var files = base.files
        files["kids/index.json"] = "changed1"
        let newer = DataVersion(built: "2099-01-01", files: files)
        let manifest = try JSONEncoder().encode(newer)

        let broken = DataUpdater(folder: folder) { url in
            url.lastPathComponent == "version.json" ? manifest : Data("not json".utf8)
        }
        let savedBroken = await broken.update()
        XCTAssertFalse(savedBroken)
        XCTAssertNil(broken.active)

        var index = try String(contentsOf: bundled.appendingPathComponent("kids/index.json"), encoding: .utf8)
        index = index.replacingOccurrences(of: "\"\(base.built)\"", with: "\"2099-01-01\"")
        let body = Data(index.utf8)
        let good = DataUpdater(folder: folder) { url in
            url.lastPathComponent == "version.json" ? manifest : body
        }
        let saved = await good.update()
        XCTAssertTrue(saved)
        XCTAssertEqual(try Catalog.load(updates: good.active).built, "2099-01-01")
    }

    func testSiteMapBecomesTwins() throws {
        let map = Data(#"{"features":[{"properties":{"slug":"a-park","category":"Park","open_season":""}}]}"#.utf8)
        let twins = try JSONDecoder().decode([String: Twin].self, from: DataUpdater.twins(fromMap: map))
        XCTAssertEqual(twins["a-park"]?.category, "Park")
        XCTAssertEqual(twins["a-park"]?.closedUntil, "")
    }

    func testUnsafePathsAreRefused() {
        XCTAssertFalse(DataUpdater.safe("../secrets"))
        XCTAssertFalse(DataUpdater.safe("/etc/hosts"))
        XCTAssertTrue(DataUpdater.safe("kids/eat-where-they-can-play.json"))
    }
}
