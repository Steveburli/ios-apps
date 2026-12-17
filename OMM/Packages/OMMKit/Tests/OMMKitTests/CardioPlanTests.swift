import XCTest
@testable import OMMKit

final class CardioPlanTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Indiana/Indianapolis")!
        return calendar
    }

    /// 2026-12-16 is a Wednesday.
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testKindsOfActivities() {
        XCTAssertEqual(CardioKind.of(activity: "Outdoor Run"), .run)
        XCTAssertEqual(CardioKind.of(activity: "Stationary Bike"), .bike)
        XCTAssertEqual(CardioKind.of(activity: "Swimming"), .swim)
        XCTAssertEqual(CardioKind.of(activity: "Interval Timer"), .hiit)
        XCTAssertEqual(CardioKind.of(activity: CardioActivity.hiit.name), .hiit)
        XCTAssertEqual(CardioKind.of(activity: CardioActivity.sport.name), .sport)
        XCTAssertEqual(CardioKind.of(activity: "Rowing Machine"), .other)
    }

    func testAttiaTargetsAddUpToThreeHoursPlusIntervals() {
        let goals = CardioGoals.attia
        XCTAssertEqual(goals.target(for: .run) + goals.target(for: .bike) + goals.target(for: .swim), 180)
        XCTAssertEqual(goals.target(for: .hiit), 30)
        XCTAssertEqual(goals.target(for: .sport), 0)
    }

    func testWeekRunsMondayToSunday() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Outdoor Run", date: date(2026, 12, 14, 7), minutes: 30)) // Monday
        log.add(CardioEntry(activity: "Outdoor Run", date: date(2026, 12, 20, 20), minutes: 20)) // Sunday
        log.add(CardioEntry(activity: "Swimming", date: date(2026, 12, 13, 9), minutes: 45)) // last Sunday
        let done = CardioWeek.minutes(in: log, weekOf: date(2026, 12, 16), calendar: calendar)
        XCTAssertEqual(done[.run], 50)
        XCTAssertNil(done[.swim])
    }

    func testPickIsTheKindFurthestBehind() {
        let goals = CardioGoals.attia
        XCTAssertEqual(CardioWeek.pick(goals: goals, done: [.run: 60, .bike: 30, .swim: 45, .hiit: 30]), .bike)
        XCTAssertEqual(CardioWeek.pick(goals: goals, done: [:]), .run)
        XCTAssertNil(CardioWeek.pick(goals: CardioGoals(targets: [:], rotation: []), done: [:]))
    }

    func testOlympicPlanShape() {
        let race = TriRace(date: date(2027, 3, 7), distance: .olympic) // a Sunday, 12 weeks out
        let weeks = TriPlanner.weeks(for: race, from: date(2026, 12, 16), calendar: calendar)
        XCTAssertEqual(weeks.count, 12)
        XCTAssertEqual(weeks.first?.start, date(2026, 12, 14, 0))
        XCTAssertEqual(weeks.last?.phase, .race)
        XCTAssertEqual(weeks[10].phase, .taper)
        XCTAssertEqual(weeks[9].phase, .peak)
        XCTAssertEqual(weeks[9].bike, 210)
        XCTAssertEqual(weeks[3].phase, .easy)
        XCTAssertLessThan(weeks[3].total, weeks[2].total)
        XCTAssertLessThan(weeks[0].total, weeks[9].total)
    }

    func testFarAwayRaceHoldsAtTheStart() {
        let race = TriRace(date: date(2027, 6, 6), distance: .sprint)
        let weeks = TriPlanner.weeks(for: race, from: date(2026, 12, 16), calendar: calendar)
        XCTAssertGreaterThan(weeks.count, 8)
        XCTAssertEqual(weeks[0].phase, .base)
        XCTAssertEqual(weeks[0].total, weeks[1].total)
        XCTAssertEqual(weeks.last?.phase, .race)
    }

    func testPastRaceHasNoPlan() {
        let race = TriRace(date: date(2026, 11, 1), distance: .sprint)
        XCTAssertTrue(TriPlanner.weeks(for: race, from: date(2026, 12, 16), calendar: calendar).isEmpty)
    }

    func testRaceThisWeekIsJustRaceWeek() {
        let race = TriRace(date: date(2026, 12, 19), distance: .half)
        let weeks = TriPlanner.weeks(for: race, from: date(2026, 12, 16), calendar: calendar)
        XCTAssertEqual(weeks.map(\.phase), [.race])
    }
}
