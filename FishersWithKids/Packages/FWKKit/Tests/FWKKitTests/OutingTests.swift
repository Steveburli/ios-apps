import XCTest
@testable import FWKKit

final class OutingTests: XCTestCase {
    private func plan(_ from: Int, _ to: Int) -> VisitPlan {
        VisitPlan(leaveBy: date(2026, 6, 13, from), arrive: date(2026, 6, 13, from, 10),
                  leavePlace: date(2026, 6, 13, to - 1, 50), home: date(2026, 6, 13, to), closes: nil)
    }

    func testNapVerdict() {
        XCTAssertNil(Outing.napVerdict(plan(13, 15), kids: [.grade]))
        XCTAssertEqual(Outing.napVerdict(plan(12, 14), kids: [.toddler]), "Overlaps the afternoon nap (1–3 PM)")
        XCTAssertEqual(Outing.napVerdict(plan(11, 12), kids: [.toddler]), "Home before the afternoon nap")
        XCTAssertEqual(Outing.napVerdict(plan(9, 11), kids: [.baby]), "Overlaps the morning nap (9:30–10:30)")
        XCTAssertEqual(Outing.napVerdict(plan(15, 17), kids: [.toddler]), "Clear of nap time")
    }

    func testHalfDayUsesPairsThenFoodAndRespectsHoursAndNever() {
        let main = place("main", extra: ["pairs_well_with": ["paired", "shut"]])
        let catalog = Catalog(places: [main, place("paired", .library), place("shut", open: "06:00", close: "07:00"),
                                       place("food", .treat), place("hidden", .treat)])
        let options = Outing.halfDayOptions(after: main, leaving: date(2026, 6, 13, 11), kids: [.toddler],
                                            catalog: catalog, never: ["hidden"])
        XCTAssertEqual(options.map(\.id), ["paired", "food"])
    }

    func testShareTextAndHeadingHome() {
        let p = plan(10, 12)
        let main = place("main")
        let text = Outing.shareText(place: main, plan: p, second: place("treat", .treat), origin: .fishers)
        XCTAssertTrue(text.contains("Leave by 10 AM from Fishers"))
        XCTAssertTrue(text.contains("Then: treat"))
        XCTAssertGreaterThan(Outing.end(p, place: main, second: place("treat", .treat)), p.leavePlace)
    }
}
