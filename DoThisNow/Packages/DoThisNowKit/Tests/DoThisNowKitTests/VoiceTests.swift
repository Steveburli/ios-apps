import XCTest
@testable import DoThisNowKit

final class VoiceTests: XCTestCase {
    func testMinutes() {
        XCTAssertEqual(VoiceText.minutes(in: "I have 20 minutes"), 20)
        XCTAssertEqual(VoiceText.minutes(in: "I've got twenty-five mins"), 25)
        XCTAssertEqual(VoiceText.minutes(in: "an hour"), 60)
        XCTAssertEqual(VoiceText.minutes(in: "half an hour"), 30)
        XCTAssertEqual(VoiceText.minutes(in: "about a quarter of an hour"), 15)
        XCTAssertEqual(VoiceText.minutes(in: "an hour and a half"), 90)
        XCTAssertEqual(VoiceText.minutes(in: "2 and a half hours"), 150)
        XCTAssertEqual(VoiceText.minutes(in: "1.5 hours"), 90)
        XCTAssertEqual(VoiceText.minutes(in: "2 hours 15 minutes"), 135)
        XCTAssertEqual(VoiceText.minutes(in: "a couple of minutes"), 2)
        XCTAssertNil(VoiceText.minutes(in: "what should I do now?"))
        XCTAssertNil(VoiceText.minutes(in: "I'm in the family room"))
    }

    func testSpot() {
        XCTAssertEqual(Spot.parse("I'm in the family room"), Spot(place: .home, room: "family room"))
        XCTAssertEqual(Spot.parse("in the laundry room"), Spot(place: .home, room: "laundry room"))
        XCTAssertEqual(Spot.parse("out in the backyard"), Spot(place: .home, room: "yard"))
        XCTAssertEqual(Spot.parse("in my home office"), Spot(place: .computer, room: "office"))
        XCTAssertEqual(Spot.parse("at the office"), Spot(place: .office))
        XCTAssertEqual(Spot.parse("I'm in the car"), Spot(place: .errand))
        XCTAssertEqual(Spot.parse("at my desk"), Spot(place: .computer))
        XCTAssertNil(Spot.parse("what should I do?"))
        XCTAssertNil(Spot.parse(nil))
        XCTAssertEqual(Spot.rooms(mentionedIn: "Clean the garage\nand the kitchen counters"), ["kitchen", "garage"])
    }

    func testParseSentence() {
        let q = VoiceQuery.parse("I'm in the family room and I have 20 minutes, what should I do?")
        XCTAssertEqual(q.minutes, 20)
        XCTAssertEqual(q.spot, Spot(place: .home, room: "family room"))
        XCTAssertFalse(q.next)
        XCTAssertTrue(VoiceQuery.parse("what should I do next").next)
    }

    func testSpoken() {
        XCTAssertEqual(VoiceText.spoken(1), "1 minute")
        XCTAssertEqual(VoiceText.spoken(20), "20 minutes")
        XCTAssertEqual(VoiceText.spoken(60), "1 hour")
        XCTAssertEqual(VoiceText.spoken(135), "2 hours and 15 minutes")
        XCTAssertEqual(VoiceText.list(["A", "B", "C"]), "A, B and C")
    }

    func testPicksTopTask() {
        var state = PlannerState()
        state.tasks = [
            makeTask("Pay bills", tier: 2, places: [.home], estimate: 15),
            makeTask("Organize closet", tier: 3, places: [.home], estimate: 90),
        ]
        let answer = engine(state).voiceAnswer(VoiceQuery(minutes: 20, spot: Spot(place: .home)))
        XCTAssertEqual(answer.pick?.title, "Pay bills")
        XCTAssertEqual(answer.available, 20)
        XCTAssertTrue(answer.text.hasPrefix("Do this now: Pay bills. It takes about 15 minutes."), answer.text)
    }

    func testRoomBoostLiftsTaskInThatRoom() {
        var state = PlannerState()
        state.tasks = [
            makeTask("Answer letters", tier: 3, places: [.home], estimate: 20),
            makeTask("Sort the toy bins", tier: 3, places: [.home], estimate: 20) { $0.notes = "family room" },
            makeTask("Call the bank", tier: 2, places: [.home], estimate: 20),
        ]
        let e = engine(state)
        let without = e.voiceAnswer(VoiceQuery(minutes: 20, spot: Spot(place: .home)))
        XCTAssertEqual(without.pick?.title, "Call the bank")
        // A room lifts a task over others in its tier, not over a higher tier.
        let picks = e.voicePicks(VoiceQuery(minutes: 20, spot: Spot(place: .home, room: "family room"))).picks
        let order = picks.filter { $0.kind == .task }.map(\.title)
        XCTAssertEqual(order.first, "Call the bank")
        XCTAssertLessThan(order.firstIndex(of: "Sort the toy bins")!, order.firstIndex(of: "Answer letters")!)
        XCTAssertEqual(picks.first { $0.title == "Sort the toy bins" }?.reasons.first, "It’s in the family room")
    }

    func testPlaceFilters() {
        var state = PlannerState()
        state.tasks = [makeTask("Mow the lawn", places: [.home], estimate: 45)]
        let answer = engine(state).voiceAnswer(VoiceQuery(minutes: 60, spot: Spot(place: .office)))
        XCTAssertNil(answer.pick)
        XCTAssertEqual(answer.text, "Nothing on your list fits in 1 hour at the office. Try giving yourself more time, or another place.")
    }

    func testEmptyList() {
        let answer = engine(PlannerState()).voiceAnswer(VoiceQuery(minutes: 30))
        XCTAssertNil(answer.pick)
        XCTAssertTrue(answer.text.hasPrefix("Your list is empty"))
    }

    func testNextSkipsTheRunningSession() {
        var state = PlannerState()
        state.tasks = [
            makeTask("First", tier: 1, places: [.home], estimate: 20),
            makeTask("Second", tier: 2, places: [.home], estimate: 20),
        ]
        state.active = ActiveSession(taskIDs: ["First"], title: "First", planned: 20, startedAt: wednesday10am, bundle: false)
        let e = engine(state)
        XCTAssertEqual(e.voiceAnswer(VoiceQuery(minutes: 30, spot: Spot(place: .home))).pick?.title, "First")
        XCTAssertEqual(e.voiceAnswer(VoiceQuery(minutes: 30, spot: Spot(place: .home), next: true)).pick?.title, "Second")
        XCTAssertEqual(e.voiceAnswer(VoiceQuery(minutes: 30, spot: Spot(place: .home), skip: 1)).pick?.title, "Second")
    }

    func testSnapshotHasEveryCellAndRooms() throws {
        var state = PlannerState()
        state.tasks = [makeTask("Vacuum the kitchen", places: [.home], estimate: 20)]
        let snapshot = engine(state).voiceSnapshot()
        XCTAssertEqual(snapshot.cells.count, Place.current.count * VoiceSnapshot.buckets.count)
        let home20 = try XCTUnwrap(snapshot.cells.first { $0.place == .home && $0.minutes == 20 })
        XCTAssertEqual(home20.picks.first?.title, "Vacuum the kitchen")
        XCTAssertEqual(home20.picks.first?.rooms, ["kitchen"])
        XCTAssertEqual(home20.picks.first?.lead, "Do this now: Vacuum the kitchen. It takes about 20 minutes.")
        XCTAssertEqual(snapshot.roomPlaces["office"], .computer)
        XCTAssertEqual(snapshot.taskCount, 1)
        XCTAssertNil(snapshot.active)
        let data = try VoiceSnapshot.encoder.encode(snapshot)
        XCTAssertEqual(try VoiceSnapshot.decoder.decode(VoiceSnapshot.self, from: data), snapshot)
        // JavaScript reads dates as plain seconds since 1970.
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["made"] as? Double, wednesday10am.timeIntervalSince1970)
    }
}
