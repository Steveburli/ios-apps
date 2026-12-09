import XCTest
@testable import DoThisNowKit

final class SomedayTests: XCTestCase {
    private func stateWithIdeas() -> PlannerState {
        var state = PlannerState()
        state.addSomeday("See the new Dune movie", categoryID: "leisure", minutes: 150, at: daysAgo(3))
        state.addSomeday("Dinner with the Smiths", categoryID: "social", withWho: "the Smiths", at: daysAgo(2))
        state.addSomeday("Try the climbing gym", at: daysAgo(1))
        return state
    }

    func testOnlyTitleIsNeeded() {
        var state = PlannerState()
        XCTAssertNil(state.addSomeday("   ", at: wednesday10am))
        let item = state.addSomeday("  Read Project Hail Mary ", at: wednesday10am)
        XCTAssertEqual(item?.title, "Read Project Hail Mary")
        XCTAssertNil(item?.categoryID)
        XCTAssertEqual(state.someday.groupID(of: item!), SomedayList.unsortedID)
        XCTAssertEqual(item?.length, 60)
    }

    func testNothingSuggestedUntilACategoryIsChecked() {
        var state = stateWithIdeas()
        state.tasks = [makeTask("Laundry", estimate: 30)]
        let context = NowContext()
        let plain = engine(state).recommend(context, available: 60)
        XCTAssertEqual(engine(state).recommendWithSomeday(context, available: 60).map(\.id), plain.map(\.id))

        state.toggleSomedayInclude("social")
        let picks = engine(state).recommendWithSomeday(context, available: 60)
        XCTAssertEqual(picks.first?.title, "Dinner with the Smiths")
        XCTAssertTrue(picks.first?.reasons.contains("With the Smiths") ?? false)
        XCTAssertFalse(picks.contains { $0.title == "See the new Dune movie" })
    }

    func testDeadlinesWin() {
        var state = stateWithIdeas()
        state.tasks = [makeTask("Taxes", estimate: 30) { $0.deadline = day(10, 20) }]
        state.toggleSomedayInclude("leisure")
        let picks = engine(state).recommendWithSomeday(NowContext(), available: 60)
        XCTAssertEqual(picks.map(\.title).prefix(2), ["Taxes", "See the new Dune movie"])
        XCTAssertEqual(picks[1].minutes, 60, "cut to the time you have")
    }

    func testDailyLimitStopsACategory() {
        var state = stateWithIdeas()
        state.toggleSomedayInclude("leisure")
        XCTAssertEqual(engine(state).somedayPicks(available: 180).first?.minutes, 90, "Leisure starts at 90 a day")

        state.logSomeday(state.someday.items[0].id, minutes: 60, finished: false, at: wednesday10am, calendar: utc)
        let pick = engine(state).somedayPicks(available: 180).first
        XCTAssertEqual(pick?.minutes, 30)
        XCTAssertTrue(pick?.reasons.contains("30m of Leisure left today") ?? false)

        state.logSomeday(state.someday.items[0].id, minutes: 30, finished: false, at: wednesday10am, calendar: utc)
        XCTAssertTrue(engine(state).somedayPicks(available: 180).isEmpty)
        // A new day starts fresh.
        XCTAssertFalse(engine(state, now: wednesday10am.addingTimeInterval(86_400)).somedayPicks(available: 180).isEmpty)
    }

    func testFinishingCrossesOffAndSkipWorks() {
        var state = stateWithIdeas()
        state.toggleSomedayInclude(SomedayList.unsortedID)
        let pick = engine(state).somedayPicks(available: 60).first!
        XCTAssertEqual(pick.title, "Try the climbing gym")
        XCTAssertTrue(engine(state).somedayPicks(available: 60, skip: [pick.id]).isEmpty)
        state.logSomeday(Engine.somedayID(from: pick.id)!, minutes: 45, finished: true, at: wednesday10am, calendar: utc)
        XCTAssertTrue(engine(state).somedayPicks(available: 60).isEmpty)
        XCTAssertEqual(state.someday.openItems.count, 2)
    }

    func testRemovingACategoryKeepsItsIdeas() {
        var state = stateWithIdeas()
        state.toggleSomedayInclude("social")
        state.removeSomedayCategory("social")
        XCTAssertEqual(state.someday.openItems.count, 3)
        XCTAssertTrue(state.someday.include.isEmpty)
        XCTAssertEqual(state.someday.grouped().last?.items.count, 2)
    }

    func testMonthlyCheckIn() {
        var state = stateWithIdeas()
        XCTAssertFalse(state.someday.checkInDue(today: day(10, 14), calendar: utc))
        XCTAssertTrue(state.someday.checkInDue(today: day(11, 14), calendar: utc))
        state.someday.lastCheckIn = day(11, 14)
        XCTAssertFalse(state.someday.checkInDue(today: day(12, 1), calendar: utc))
        XCTAssertTrue(state.someday.checkInDue(today: day(12, 14), calendar: utc))
    }

    func testOldFilesLoadWithStarterCategories() throws {
        let state = try JSONDecoder().decode(PlannerState.self, from: Data("{}".utf8))
        XCTAssertEqual(state.someday.categories.map(\.name), ["Social", "Leisure", "Places to go"])
        XCTAssertTrue(state.someday.items.isEmpty)

        var saved = stateWithIdeas()
        saved.toggleSomedayInclude("leisure")
        let back = try JSONDecoder().decode(PlannerState.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(back.someday, saved.someday)
    }
}
