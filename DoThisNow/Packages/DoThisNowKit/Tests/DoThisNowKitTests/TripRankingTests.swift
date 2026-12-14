import XCTest
@testable import DoThisNowKit

final class TripRankingTests: XCTestCase {
    // 10:00 AM to 2:00 PM: four hours.
    private let trip = Trip(id: "t", name: "Day out", day: day(11, 14), startMinute: 600, endMinute: 840)

    private func stop(_ id: String, stay: Int, fixed: Int? = nil, onDay: Bool = true, order: Double, done: Bool = false) -> TripStop {
        TripStop(id: id, tripID: "t", title: id, stayMinutes: stay, fixedMinute: fixed, onDay: onDay, order: order, done: done)
    }

    func testRankingOnlyNeededWhenPicksDontFit() {
        let fits = TripPlanner(trip: trip, stops: [stop("a", stay: 60, order: 1), stop("b", stay: 60, onDay: false, order: 1)])
        XCTAssertTrue(TripRanking.allFit(fits))
        let tooMuch = TripPlanner(trip: trip, stops: [stop("a", stay: 120, order: 1), stop("b", stay: 120, onDay: false, order: 1),
                                                     stop("c", stay: 60, onDay: false, order: 2)])
        XCTAssertFalse(TripRanking.allFit(tooMuch))
    }

    func testEveryonesSecondChoiceBeatsOneFirstAndOneLast() {
        // a: 1st for Ann, 3rd for Ben. b: 2nd for both. c: 3rd for Ann, 1st for Ben.
        let planner = TripPlanner(trip: trip, stops: [stop("a", stay: 100, order: 1), stop("b", stay: 100, order: 2),
                                                     stop("c", stay: 100, order: 3)])
        let result = TripRanking.combine(planner, rankings: [
            PersonRanking(name: "Ann", order: ["a", "b", "c"]),
            PersonRanking(name: "Ben", order: ["c", "b", "a"]),
            PersonRanking(name: "Cat", order: ["b", "a", "c"]),
        ])
        XCTAssertEqual(result.picks.map(\.stop.id), ["b", "a", "c"])
        XCTAssertEqual(result.picks.first?.points, 5)
        // Four hours holds two 100-minute stops, not three.
        XCTAssertEqual(result.included.map(\.stop.id), ["b", "a"])
        XCTAssertEqual(result.left.map(\.stop.id), ["c"])
        XCTAssertTrue(result.left[0].reason.contains("didn’t fit"))
        XCTAssertEqual(result.changes.first { $0.id == "c" }?.onDay, false)
    }

    func testTieGoesToTheShorterStop() {
        let planner = TripPlanner(trip: trip, stops: [stop("long", stay: 90, order: 1), stop("short", stay: 30, order: 2)])
        let result = TripRanking.combine(planner, rankings: [
            PersonRanking(name: "Ann", order: ["long", "short"]),
            PersonRanking(name: "Ben", order: ["short", "long"]),
        ])
        XCTAssertEqual(result.picks.map(\.stop.id), ["short", "long"])
        XCTAssertTrue(result.picks[0].tied)
        XCTAssertTrue(result.picks[0].reason.contains("shorter"))
    }

    func testFixedStopsStayPutAndWinnersFitAroundThem() {
        // Lunch is fixed at noon for 60 minutes. Each flexible stop is 60 minutes.
        let planner = TripPlanner(trip: trip, stops: [
            stop("lunch", stay: 60, fixed: 720, order: 1),
            stop("a", stay: 60, onDay: false, order: 1),
            stop("b", stay: 60, onDay: false, order: 2),
            stop("c", stay: 60, onDay: false, order: 3),
            stop("d", stay: 60, onDay: false, order: 4),
        ])
        let result = TripRanking.combine(planner, rankings: [PersonRanking(name: "Ann", order: ["d", "c", "b", "a"])])
        // 10-12 holds two stops, lunch 12-1, then one more before 2.
        XCTAssertEqual(result.included.map(\.stop.id), ["d", "c", "b"])
        let day = result.changes.filter(\.onDay).sorted { $0.order < $1.order }.map(\.id)
        XCTAssertEqual(day.count, 4)
        XCTAssertEqual(day.firstIndex(of: "lunch"), 2)
        var after = planner
        after.stops = result.changes
        XCTAssertTrue(after.schedule().warnings.isEmpty)
        XCTAssertEqual(after.schedule().overEnd, 0)
    }

    func testListsIgnoreDeletedStopsAndAddNewOnesAtTheEnd() {
        let candidates = [stop("a", stay: 30, order: 1), stop("b", stay: 30, order: 2), stop("new", stay: 30, order: 3)]
        XCTAssertEqual(TripRanking.normalized(["b", "gone", "a", "b"], candidates: candidates), ["b", "a", "new"])
    }

    func testMergeKeepsTheNewerListForEachPerson() {
        let old = Date(timeIntervalSince1970: 100), new = Date(timeIntervalSince1970: 200)
        let mine = ["me": PersonRanking(name: "Me", order: ["a"], at: new), "you": PersonRanking(name: "You", order: ["a"], at: old)]
        let theirs = ["me": PersonRanking(name: "Me", order: ["b"], at: old), "you": PersonRanking(name: "You", order: ["b"], at: new),
                      "them": PersonRanking(name: "Them", order: ["c"], at: old)]
        let merged = TripRanking.merged(mine, theirs)
        XCTAssertEqual(merged["me"]?.order, ["a"])
        XCTAssertEqual(merged["you"]?.order, ["b"])
        XCTAssertEqual(merged["them"]?.order, ["c"])
    }

    func testOldTripsDecodeWithNoRankings() throws {
        let json = #"{"id":"t","name":"Old","day":"2026-11-14","startMinute":600,"endMinute":840,"walkLimit":30}"#
        let decoded = try JSONDecoder().decode(Trip.self, from: Data(json.utf8))
        XCTAssertTrue(decoded.rankings.isEmpty)
        var withRanks = decoded
        withRanks.rankings["p"] = PersonRanking(name: "Ann", order: ["a"], at: Date(timeIntervalSince1970: 5))
        let round = try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(withRanks))
        XCTAssertEqual(round.rankings["p"]?.order, ["a"])
    }
}
