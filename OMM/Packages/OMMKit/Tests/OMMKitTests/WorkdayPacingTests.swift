import XCTest
@testable import OMMKit

/// Workday pacing: rests spread across the workday, the latest start and the nudges.
final class WorkdayPacingTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-12-02 is a Wednesday; 12-05 and 12-06 are the weekend.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 2) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private var on: PacingSettings {
        PacingSettings(enabled: true, name: "Steve")
    }

    // MARK: The math

    func testRestAtNineAndAtOne() {
        // 9 sets as 3 supersets, 480 minutes: (480 − 9) ÷ 2 = 235.5.
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(9), end: at(17), sets: 9), 235)
        // 240 minutes left: (240 − 9) ÷ 2 = 115.5.
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(13), end: at(17), sets: 9), 115)
        // One group, 3 sets at 1:00: (240 − 3) ÷ 2 = 118.5.
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(13), end: at(17), sets: 3), 118)
    }

    func testCardioComesOutOfTheDay() {
        // (240 − 9 − 15) ÷ 2 = 108.
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(13), end: at(17), sets: 9, cardioMinutes: 15), 108)
    }

    func testNoRestWithOneSetAndNeverNegative() {
        XCTAssertNil(WorkdayPacing.restMinutesIfStartingNow(at(9), end: at(17), sets: 1))
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(16, 58), end: at(17), sets: 9), 0)
    }

    func testRestDuringTheWorkoutKeepsTheSchedule() {
        // First superset started at 1:00 and done at 1:03: 6 sets and 2 rests left.
        let seconds = WorkdayPacing.restSeconds(from: at(13, 3), until: at(17), setsLeft: 6, restsLeft: 2)
        // (237 − 6) ÷ 2 = 115.5 minutes.
        XCTAssertEqual(seconds, 6930)
        // Running late: same sets left at 2:03 → (177 − 6) ÷ 2 = 85.5 minutes.
        XCTAssertEqual(WorkdayPacing.restSeconds(from: at(14, 3), until: at(17), setsLeft: 6, restsLeft: 2), 5130)
    }

    func testLatestStart() {
        // 9 sets + 2 × 20 = 49 minutes → 4:11.
        XCTAssertEqual(WorkdayPacing.minutesNeeded(sets: 9, restMinutes: 20), 49)
        XCTAssertEqual(WorkdayPacing.latestStart(end: at(17), sets: 9, minRestMinutes: 20), at(16, 11))
        // Starting right at the latest start gives exactly the minimum rest.
        XCTAssertEqual(WorkdayPacing.restMinutesIfStartingNow(at(16, 11), end: at(17), sets: 9), 20)
        // With 10 min of cardio: 4:01.
        XCTAssertEqual(WorkdayPacing.latestStart(end: at(17), sets: 9, minRestMinutes: 20, cardioMinutes: 10), at(16, 1))
    }

    // MARK: Status

    func testStatusThroughTheDay() {
        func status(_ now: Date, started: Bool = false, settings: PacingSettings? = nil) -> WorkdayPacing.Status {
            WorkdayPacing.status(settings: settings ?? on, sets: 9, startedToday: started, now: now, calendar: utc)
        }
        XCTAssertEqual(status(at(8)), .beforeWork(startsAt: at(9), restMinutes: 235, latestStart: at(16, 11), end: at(17)))
        XCTAssertEqual(status(at(13)), .open(restMinutes: 115, latestStart: at(16, 11), end: at(17)))
        XCTAssertEqual(status(at(16, 30)), .tight(restMinutes: 10, end: at(17)))
        XCTAssertEqual(status(at(17)), .afterWork)
        XCTAssertEqual(status(at(13), started: true), .doneToday)
        XCTAssertEqual(status(at(13, day: 5)), .dayOff)
        XCTAssertEqual(status(at(13), settings: PacingSettings()), .off)
        XCTAssertEqual(WorkdayPacing.status(settings: on, sets: 0, startedToday: false, now: at(13), calendar: utc),
                       .nothingToDo)
    }

    // MARK: Notifications

    func testTodaysNudgesWarningAndLastCall() {
        let today = WorkdayPacing.plan(settings: on, sets: 9, skipToday: false, now: at(8), calendar: utc)
            .filter { utc.isDate($0.date, inSameDayAs: at(8)) }
        // Nudges every hour from 9 while before 3:31 (10 min short of the 3:41 warning).
        XCTAssertEqual(today.map(\.date), [at(9), at(10), at(11), at(12), at(13), at(14), at(15), at(15, 41), at(16, 11)])
        XCTAssertEqual(today.map(\.kind), Array(repeating: .nudge, count: 7) + [.warning, .lastCall])
        XCTAssertEqual(today[0].body,
                       "Hey Steve, if you start your workout now, you can rest about 3 hours 55 minutes between supersets.")
        XCTAssertEqual(today[4].body,
                       "Hey Steve, if you start your workout now, you can rest about 1 hour 55 minutes between supersets.")
        XCTAssertEqual(today[7].body, "If you don't start by 4:11, you'll have to work out after work.")
        XCTAssertEqual(today[8].body, "Start now and rest 20 minutes between supersets to finish by 5:00.")
    }

    func testOnlyFutureTimesAndSkipToday() {
        let afternoon = WorkdayPacing.plan(settings: on, sets: 9, skipToday: false, now: at(12, 30), calendar: utc)
            .filter { utc.isDate($0.date, inSameDayAs: at(12)) }
        XCTAssertEqual(afternoon.map(\.date), [at(13), at(14), at(15), at(15, 41), at(16, 11)])

        let skipped = WorkdayPacing.plan(settings: on, sets: 9, skipToday: true, now: at(8), calendar: utc)
        XCTAssertFalse(skipped.contains { utc.isDate($0.date, inSameDayAs: at(8)) })
    }

    func testSkipsWeekendsAndPlansThreeWorkdays() {
        // From Thursday: Thursday, Friday, then Monday.
        let plan = WorkdayPacing.plan(settings: on, sets: 9, skipToday: false, now: at(7, day: 3), calendar: utc)
        let days = Set(plan.map { utc.component(.day, from: $0.date) })
        XCTAssertEqual(days, [3, 4, 7])
        XCTAssertLessThanOrEqual(plan.count, 9 * WorkdayPacing.workdaysAhead)
    }

    func testNothingWhenOffOrItCannotFit() {
        XCTAssertTrue(WorkdayPacing.plan(settings: PacingSettings(), sets: 9, skipToday: false,
                                         now: at(8), calendar: utc).isEmpty)
        var short = on
        short.workEnd = TimeOfDay(hour: 9, minute: 45)
        XCTAssertTrue(WorkdayPacing.plan(settings: short, sets: 9, skipToday: false, now: at(8), calendar: utc).isEmpty)
    }

    func testEveryNinetyMinutes() {
        var settings = on
        settings.everyMinutes = 90
        let today = WorkdayPacing.plan(settings: settings, sets: 9, skipToday: false, now: at(8), calendar: utc)
            .filter { utc.isDate($0.date, inSameDayAs: at(8)) && $0.kind == .nudge }
        XCTAssertEqual(today.map(\.date), [at(9), at(10, 30), at(12), at(13, 30), at(15)])
    }

    // MARK: Wording and saving

    func testWording() {
        XCTAssertEqual(WorkdayPacing.greeting(""), "Hey")
        XCTAssertEqual(WorkdayPacing.greeting(" Steve "), "Hey Steve")
        XCTAssertEqual(WorkdayPacing.durationText(1), "1 minute")
        XCTAssertEqual(WorkdayPacing.durationText(58), "58 minutes")
        XCTAssertEqual(WorkdayPacing.durationText(60), "1 hour")
        XCTAssertEqual(WorkdayPacing.durationText(68), "1 hour 8 minutes")
        XCTAssertEqual(WorkdayPacing.durationText(120), "2 hours")
        XCTAssertEqual(WorkdayPacing.shortDurationText(20), "20 min")
        XCTAssertEqual(WorkdayPacing.shortDurationText(115), "1 hr 55 min")
        XCTAssertEqual(WorkdayPacing.shortDurationText(120), "2 hr")
        XCTAssertEqual(WorkdayPacing.clockText(at(14, 11), calendar: utc), "2:11")
        XCTAssertEqual(WorkdayPacing.clockText(at(12, 5), calendar: utc), "12:05")
        XCTAssertEqual(WorkdayPacing.clockText(at(0, 30), calendar: utc), "12:30")
    }

    func testSettingsDecodeOldSavesWithDefaults() throws {
        let data = Data(#"{"enabled":true}"#.utf8)
        let settings = try JSONDecoder().decode(PacingSettings.self, from: data)
        XCTAssertTrue(settings.enabled)
        XCTAssertEqual(settings.workStart, TimeOfDay(hour: 9, minute: 0))
        XCTAssertEqual(settings.workEnd, TimeOfDay(hour: 17, minute: 0))
        XCTAssertEqual(settings.minRestMinutes, 20)
        XCTAssertEqual(settings.workdays, PacingSettings.weekdays)

        var changed = on
        changed.minRestMinutes = 25
        let round = try JSONDecoder().decode(PacingSettings.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(round, changed)
    }

    func testCardShowsOnlyWhenThereIsSomethingToAct() {
        let status = { (now: Date, started: Bool, sets: Int) in
            WorkdayPacing.status(settings: self.on, sets: sets, startedToday: started, now: now, calendar: self.utc)
        }
        XCTAssertTrue(status(at(13), false, 9).showsCard)
        XCTAssertTrue(status(at(16, 30), false, 9).showsCard)
        XCTAssertFalse(status(at(7), false, 9).showsCard)
        XCTAssertFalse(status(at(18), false, 9).showsCard)
        XCTAssertFalse(status(at(13), true, 9).showsCard)
        XCTAssertFalse(status(at(13), false, 0).showsCard)
        XCTAssertFalse(status(at(13, day: 5), false, 9).showsCard)
        XCTAssertFalse(WorkdayPacing.status(settings: PacingSettings(), sets: 9, startedToday: false,
                                            now: at(13), calendar: utc).showsCard)
    }
}
