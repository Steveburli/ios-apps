import XCTest
@testable import OMMKit

final class QuickTimerTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Indiana/Indianapolis")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testOnlyOneRunsAtATime() {
        var log = QuickTimerLog()
        XCTAssertTrue(log.start(at: date(30, 9)))
        XCTAssertFalse(log.start(at: date(30, 10)))
        XCTAssertEqual(log.timers.count, 1)
        XCTAssertEqual(log.running?.seconds(now: date(30, 9, 5)), 300)
        XCTAssertEqual(log.stop(at: date(30, 9, 30))?.seconds(now: date(31, 9)), 1800)
        XCTAssertNil(log.running)
        XCTAssertNil(log.stop(at: date(30, 11)))
        XCTAssertTrue(log.start(at: date(30, 12)))
        XCTAssertEqual(log.timers.first?.start, date(30, 12))
    }

    func testNamingMovesItOutOfUntitledAndKeepsTheTimes() {
        var log = QuickTimerLog()
        log.start(at: date(30, 9))
        let id = log.timers[0].id
        log.describe(id: id, title: "  ", details: "", cardioActivity: nil)
        XCTAssertTrue(log.timers[0].isUntitled)
        log.stop(at: date(30, 10))
        XCTAssertEqual(log.untitled.map(\.id), [id])
        log.describe(id: id, title: " Yard work ", details: "Leaves", cardioActivity: nil)
        XCTAssertTrue(log.untitled.isEmpty)
        XCTAssertEqual(log.titled.first?.title, "Yard work")
        XCTAssertEqual(log.titled.first?.end, date(30, 10))
    }

    func testCardioEntryOnlyWhenStoppedAndTagged() {
        var timer = QuickTimer(start: date(30, 9), cardioActivity: "Outdoor Run")
        XCTAssertNil(timer.cardioEntry)
        timer.end = date(30, 9, 25)
        XCTAssertEqual(timer.cardioEntry?.minutes, 25)
        XCTAssertEqual(timer.cardioEntry?.id, timer.id)
        timer.cardioActivity = nil
        XCTAssertNil(timer.cardioEntry)
    }

    func testReminderIsThatEveningOnce() {
        var log = QuickTimerLog(timers: [QuickTimer(start: date(30, 9), end: date(30, 10)),
                                         QuickTimer(start: date(30, 14), end: date(30, 15))])
        XCTAssertEqual(log.reminder(now: date(30, 16), calendar: calendar), .init(date: date(30, 20, 30), count: 2))
        XCTAssertNil(log.reminder(now: date(30, 21), calendar: calendar))
        log = QuickTimerLog(timers: [QuickTimer(start: date(30, 21), end: date(30, 22))])
        XCTAssertEqual(log.reminder(now: date(30, 22), calendar: calendar)?.date, date(31, 20, 30))
        log = QuickTimerLog(timers: [QuickTimer(start: date(30, 9), end: date(30, 10), title: "Walk")])
        XCTAssertNil(log.reminder(now: date(30, 11), calendar: calendar))
    }
}
