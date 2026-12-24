import XCTest
@testable import DoThisNowKit

final class AlertOutingTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Indiana/Indianapolis")!
        return c
    }

    func testStagesForALongTimer() {
        let stages = TimerAlerts.stages(total: 1200)
        XCTAssertEqual(stages.map(\.stage), [.gentle, .firm, .strong, .final])
        XCTAssertEqual(stages.map(\.at), [960, 1080, 1140, 1200])
    }

    func testShortTimersSkipCrowdedStages() {
        XCTAssertEqual(TimerAlerts.stages(total: 300).map(\.stage), [.gentle, .firm, .final])
        XCTAssertEqual(TimerAlerts.stages(total: 60).map(\.stage), [.final])
        XCTAssertTrue(TimerAlerts.stages(total: 0).isEmpty)
    }

    func testHeadsUpWindowFollowsItsEvent() {
        var state = PlannerState()
        let day = CalendarDay(key: "2026-12-24")!
        let event = PlannerEvent(title: "Leave", day: day, start: 8 * 60, end: 9 * 60, minStay: 30, travel: 0)
        state.events = [event]
        state.setHeadsUp(HeadsUp(ref: .event, refID: event.id, title: "old", day: day, start: 0, warn: 20), for: .event, event.id)
        state.events[0].start = 7 * 60 + 30
        let window = state.headsUpWindows(calendar: calendar).first
        XCTAssertEqual(window?.title, "Leave")
        XCTAssertEqual(window?.deadline, day.date(atMinute: 450, calendar: calendar))
        XCTAssertEqual(window?.warnAt, day.date(atMinute: 430, calendar: calendar))
        state.events = []
        XCTAssertTrue(state.headsUpWindows(calendar: calendar).isEmpty)
    }

    func testOutingFit() {
        let rainy = Outing(title: "Library", goodInRain: true, company: [.boys])
        XCTAssertTrue(rainy.fits(.boys, raining: true))
        XCTAssertFalse(rainy.fits(.family, raining: false))
        let park = Outing(title: "Park")
        XCTAssertTrue(park.fits(.family, raining: false))
        XCTAssertFalse(park.fits(.family, raining: true))
    }

    func testSavedDataStillLoadsAndKeepsTheNewLists() throws {
        let old = try JSONDecoder().decode(PlannerState.self, from: Data("{}".utf8))
        XCTAssertTrue(old.outings.isEmpty)
        XCTAssertTrue(old.settings.timerAlerts)
        XCTAssertNil(old.context.company)
        var state = PlannerState()
        state.saveOuting(Outing(title: "Zoo", company: [.family]))
        state.context.company = .family
        let copy = try JSONDecoder().decode(PlannerState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(copy.outings.first?.title, "Zoo")
        XCTAssertEqual(copy.context.company, .family)
    }
}
