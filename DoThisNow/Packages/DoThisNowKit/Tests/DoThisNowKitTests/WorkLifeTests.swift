import XCTest
@testable import DoThisNowKit

/// Work and personal tasks: the work-hours window, and the one filter
/// (`PlannerState.scoped`, applied by `Engine.init`) that every screen reads through.
final class WorkLifeTests: XCTestCase {
    private func zone(_ id: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: id)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// A moment in 2026, read as wall-clock time in `calendar`.
    private func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, second: Int = 0,
                    in calendar: Calendar = utc) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    /// "Report" is in the Work list in Reminders, "Laundry" is personal,
    /// "Expenses" was set to Work by hand, and "Call mom" is in the Inbox.
    private func sample() -> PlannerState {
        var state = PlannerState()
        state.settings.work.on = false
        state.workLife.workLists = ["work-list"]
        state.tasks = [
            makeTask("Report", tier: 1, places: [.anywhere], estimate: 60) { $0.reminderID = "r1"; $0.reminderListID = "work-list" },
            makeTask("Laundry", tier: 2, places: [.anywhere], estimate: 30) { $0.reminderID = "r2"; $0.reminderListID = "home-list" },
            makeTask("Expenses", tier: 2, places: [.anywhere], estimate: 20) { $0.area = .work },
        ]
        state.inboxItems = [InboxItem(id: "call", title: "Call mom", minutes: 10, created: daysAgo(1))]
        return state
    }

    private func titles(_ state: PlannerState, at date: Date, calendar: Calendar = utc) -> Set<String> {
        let e = Engine(state: state, now: date, formats: Formats(calendar: calendar))
        return Set(e.state.activeTasks.map(\.title))
    }

    // MARK: What kind a task is

    func testAreaComesFromTheTaskThenTheListThenPersonal() {
        var state = sample()
        XCTAssertEqual(state.area(of: state.task("Report")!), .work)
        XCTAssertEqual(state.area(of: state.task("Laundry")!), .personal)
        XCTAssertEqual(state.area(of: state.task("Expenses")!), .work)
        XCTAssertEqual(state.area(of: SourceRef(.inbox, "call")), .personal)

        state.updateTask("Report") { $0.area = .personal }
        XCTAssertEqual(state.area(of: state.task("Report")!), .personal, "set by hand beats the list")
    }

    // MARK: The window

    func testDefaultIsWeekdaysEightToFive() {
        let window = WorkWindow()
        XCTAssertEqual(window.days, [1, 2, 3, 4, 5])
        XCTAssertEqual(window.start, 8 * 60)
        XCTAssertEqual(window.end, 17 * 60)
    }

    func testEightIsInAndFiveIsOut() {
        let window = WorkWindow()
        XCTAssertFalse(window.contains(at(10, 14, 7, 59, second: 59), calendar: utc))
        XCTAssertTrue(window.contains(at(10, 14, 8, 0), calendar: utc))
        XCTAssertTrue(window.contains(at(10, 14, 16, 59, second: 59), calendar: utc))
        XCTAssertFalse(window.contains(at(10, 14, 17, 0), calendar: utc), "work is over at exactly 5:00 PM")
        XCTAssertFalse(window.contains(at(10, 14, 17, 0, second: 1), calendar: utc))
    }

    func testWeekendsAreNeverWorkTime() {
        let window = WorkWindow()
        XCTAssertTrue(window.contains(at(10, 16, 12), calendar: utc), "Friday")
        XCTAssertFalse(window.contains(at(10, 17, 12), calendar: utc), "Saturday")
        XCTAssertFalse(window.contains(at(10, 18, 12), calendar: utc), "Sunday")
        XCTAssertTrue(window.contains(at(10, 19, 12), calendar: utc), "Monday")
    }

    func testChangedDaysAndHours() {
        let window = WorkWindow(days: [6], start: 10 * 60, end: 14 * 60)
        XCTAssertTrue(window.contains(at(10, 17, 10), calendar: utc), "Saturday shift")
        XCTAssertFalse(window.contains(at(10, 17, 14), calendar: utc))
        XCTAssertFalse(window.contains(at(10, 14, 11), calendar: utc), "Wednesday is off now")
    }

    func testAnOvernightShiftRunsPastMidnight() {
        let window = WorkWindow(days: [5], start: 22 * 60, end: 6 * 60)
        XCTAssertTrue(window.contains(at(10, 16, 23), calendar: utc), "Friday night")
        XCTAssertTrue(window.contains(at(10, 17, 5, 59), calendar: utc), "early Saturday, same shift")
        XCTAssertFalse(window.contains(at(10, 17, 6), calendar: utc))
        XCTAssertFalse(window.contains(at(10, 17, 23), calendar: utc), "Saturday night isn't a shift")
    }

    func testTheWindowIsReadInThePhonesTimeZone() {
        let window = WorkWindow()
        // 9:30 PM UTC on Wednesday Oct 14: 5:30 PM in New York, 4:30 PM in Chicago, 2:30 PM in Los Angeles.
        let instant = at(10, 14, 21, 30)
        XCTAssertFalse(window.contains(instant, calendar: zone("America/New_York")))
        XCTAssertTrue(window.contains(instant, calendar: zone("America/Chicago")))
        XCTAssertTrue(window.contains(instant, calendar: zone("America/Los_Angeles")))
        XCTAssertFalse(window.contains(instant, calendar: utc))
        // Exactly 5:00 PM in New York is out there but 4:00 PM in Chicago.
        let fiveInNewYork = at(10, 14, 17, in: zone("America/New_York"))
        XCTAssertFalse(window.contains(fiveInNewYork, calendar: zone("America/New_York")))
        XCTAssertTrue(window.contains(fiveInNewYork, calendar: zone("America/Chicago")))
    }

    func testTimeZoneCanMoveTheWeekday() {
        let window = WorkWindow()
        // 2:00 AM UTC Saturday is still Friday 7:00 PM in Los Angeles (out), and
        // 1:00 PM Saturday in Tokyo (a weekend, out). 11:00 PM UTC Sunday is
        // already 8:00 AM Monday in Tokyo (in).
        XCTAssertFalse(window.contains(at(10, 17, 2), calendar: zone("America/Los_Angeles")))
        XCTAssertFalse(window.contains(at(10, 17, 2), calendar: zone("Asia/Tokyo")))
        XCTAssertTrue(window.contains(at(10, 18, 23), calendar: zone("Asia/Tokyo")))
    }

    func testDaylightSavingDoesNotShiftTheHours() {
        let eastern = zone("America/New_York")
        // Clocks fell back on Sunday Nov 1, 2026. 8:00 AM on Monday Nov 2 is 1:00 PM UTC, not noon.
        XCTAssertTrue(WorkWindow().contains(at(11, 2, 13), calendar: eastern))
        XCTAssertFalse(WorkWindow().contains(at(11, 2, 12, 59), calendar: eastern))
    }

    func testADayOffHasNoWorkTime() {
        var state = sample()
        XCTAssertTrue(state.isWorkTime(at: wednesday10am, calendar: utc))
        state.updateDay(day(10, 14)) { $0.noWork = true }
        XCTAssertFalse(state.isWorkTime(at: wednesday10am, calendar: utc))
        XCTAssertTrue(state.isWorkTime(at: at(10, 15, 10), calendar: utc), "only that day")
    }

    // MARK: Days off you pick

    func testPickedDaysOffHaveNoWorkTasks() {
        var state = sample()
        state.setDaysOff([day(10, 14), day(10, 16)], from: day(10, 14))
        XCTAssertEqual(state.daysOff(from: day(10, 14)), [day(10, 14), day(10, 16)])
        XCTAssertEqual(titles(state, at: wednesday10am), ["Laundry"])
        XCTAssertEqual(titles(state, at: at(10, 15, 10)), ["Report", "Laundry", "Expenses"], "Thursday is a work day")
        XCTAssertEqual(titles(state, at: at(10, 16, 10)), ["Laundry"])
    }

    func testHolidaysAreNotDaysOffUnlessPicked() {
        // Thanksgiving 2026 is Thursday, November 26.
        var state = sample()
        XCTAssertTrue(state.isWorkTime(at: at(11, 26, 10), calendar: utc))
        state.setDaysOff([day(11, 26)], from: day(10, 14))
        XCTAssertFalse(state.isWorkTime(at: at(11, 26, 10), calendar: utc))
    }

    func testSettingDaysOffReplacesThePickFromTodayOn() {
        var state = sample()
        state.updateDay(day(10, 13)) { $0.noWork = true }   // yesterday: left alone
        state.setDaysOff([day(10, 15), day(10, 20)], from: day(10, 14))
        state.setDaysOff([day(10, 20), day(10, 22)], from: day(10, 14))
        XCTAssertEqual(state.daysOff(from: day(10, 14)), [day(10, 20), day(10, 22)])
        XCTAssertFalse(state.dayConfig(day(10, 15)).noWork, "unpicked")
        XCTAssertTrue(state.dayConfig(day(10, 13)).noWork, "days before today aren't touched")

        state.setDaysOff([], from: day(10, 14))
        XCTAssertEqual(state.daysOff(from: day(10, 14)), [])
    }

    func testPickedDaysBeforeTodayAreIgnored() {
        var state = sample()
        state.setDaysOff([day(10, 12), day(10, 14)], from: day(10, 14))
        XCTAssertFalse(state.dayConfig(day(10, 12)).noWork)
        XCTAssertEqual(state.daysOff(from: day(10, 14)), [day(10, 14)])
    }

    func testADayOffKeepsTheOtherDaySettings() {
        var state = sample()
        state.updateDay(day(10, 16)) { $0.dinner = .oven }
        state.setDaysOff([day(10, 16)], from: day(10, 14))
        state.setDaysOff([], from: day(10, 14))
        XCTAssertEqual(state.dayConfig(day(10, 16)).dinner, .oven)
    }

    func testTheDayLeavesOutTheWorkBlockOnAPickedDayOff() {
        var state = sample()
        state.settings.work.on = true
        XCTAssertEqual(engine(state, now: wednesday10am).planDay(day(10, 15)).rocks.count, 1)
        state.setDaysOff([day(10, 15)], from: day(10, 14))
        XCTAssertEqual(engine(state, now: wednesday10am).planDay(day(10, 15)).rocks, [])
    }

    func testNextChangeSkipsADayOff() {
        var state = sample()
        // Wednesday 6 PM; Thursday is off, so work starts again Friday at 8.
        state.setDaysOff([day(10, 15)], from: day(10, 14))
        XCTAssertEqual(state.nextWorkChange(after: at(10, 14, 18), calendar: utc), at(10, 16, 8))
    }

    func testDaysOffSurviveSaving() throws {
        var state = sample()
        state.setDaysOff([day(10, 20)], from: day(10, 14))
        let copy = try JSONDecoder().decode(PlannerState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(copy.daysOff(from: day(10, 14)), [day(10, 20)])
    }

    // MARK: The filter

    func testDuringWorkHoursBothShow() {
        XCTAssertEqual(titles(sample(), at: wednesday10am), ["Report", "Laundry", "Expenses"])
    }

    func testAfterHoursWorkTasksAreGone() {
        let state = sample()
        XCTAssertEqual(titles(state, at: at(10, 14, 17, 0)), ["Laundry"], "exactly 5:00 PM")
        XCTAssertEqual(titles(state, at: at(10, 14, 7, 59)), ["Laundry"])
        XCTAssertEqual(titles(state, at: at(10, 17, 10)), ["Laundry"], "Saturday")
    }

    func testTheQuickFilterOnlyWorksDuringWorkHours() {
        var state = sample()
        state.workLife.filter = .work
        XCTAssertEqual(titles(state, at: wednesday10am), ["Report", "Expenses"])
        XCTAssertEqual(titles(state, at: at(10, 14, 18)), ["Laundry"], "after hours it's personal only, whatever the filter")

        state.workLife.filter = .personal
        XCTAssertEqual(titles(state, at: wednesday10am), ["Laundry"])
        let e = engine(state)
        XCTAssertEqual(e.inbox(external: []).map(\.task.title).sorted(), ["Call mom", "Laundry"])
    }

    func testTurningTheSplitOffShowsEverything() {
        var state = sample()
        state.workLife.on = false
        XCTAssertEqual(titles(state, at: at(10, 17, 22)), ["Report", "Laundry", "Expenses"])
    }

    func testTellMeWhatToDoNeverPicksWorkAfterHours() {
        let state = sample()
        var context = NowContext()
        context.place = .home
        let evening = engine(state, now: at(10, 14, 19))
        let picks = evening.recommend(context, available: 120)
        XCTAssertFalse(picks.isEmpty)
        XCTAssertTrue(picks.allSatisfy { pick in pick.tasks.allSatisfy { $0.title == "Laundry" } })

        let morning = engine(state, now: wednesday10am).recommend(context, available: 120)
        XCTAssertTrue(morning.flatMap(\.tasks).contains { $0.title == "Report" })
    }

    func testTheInboxLeavesOutWorkAfterHours() {
        var state = sample()
        state.inbox.app.hiddenLists = []
        state.inbox.reminders.on = true
        let reminder = SourceTask(ref: SourceRef(.reminders, "r9"), title: "Quarterly deck", listID: "work-list", listName: "Work")
        let daytime = engine(state).inbox(external: [reminder]).map(\.task.title)
        XCTAssertTrue(daytime.contains("Report"))
        XCTAssertTrue(daytime.contains("Quarterly deck"))

        let night = engine(state, now: at(10, 14, 20)).inbox(external: [reminder]).map(\.task.title)
        XCTAssertEqual(Set(night), ["Laundry", "Call mom"])
    }

    func testTheDayLeavesOutWorkBlocksAndSuggestionsAfterHours() {
        var state = sample()
        state.blocks = [
            TimeBlock(ref: SourceRef(.app, "Report"), title: "Report", day: day(10, 14), start: 19 * 60, minutes: 60),
            TimeBlock(ref: SourceRef(.app, "Laundry"), title: "Laundry", day: day(10, 14), start: 20 * 60, minutes: 30),
        ]
        state.updateDay(day(10, 15)) { $0.queue = [SourceRef(.app, "Expenses"), SourceRef(.inbox, "call")] }

        let evening = engine(state, now: at(10, 14, 18))
        XCTAssertEqual(evening.state.blocks.map(\.title), ["Laundry"])
        XCTAssertEqual(evening.state.queue(on: day(10, 15)), [SourceRef(.inbox, "call")])
        let plan = evening.planDay(day(10, 14))
        XCTAssertFalse(plan.items.flatMap(\.chunk.tasks).contains { $0.title == "Report" || $0.title == "Expenses" })
        XCTAssertFalse(evening.nudges().contains { $0.task.title == "Report" })
    }

    func testScopingNeverTouchesTheSavedState() {
        let state = sample()
        _ = engine(state, now: at(10, 14, 22))
        XCTAssertEqual(state.tasks.count, 3)
        XCTAssertEqual(state.scoped(at: wednesday10am, calendar: utc), state, "nothing hidden, nothing copied")
    }

    func testASnoozedWorkTaskStaysQuietAfterHours() {
        let state = sample()
        let report = state.task("Report")!, laundry = state.task("Laundry")!
        XCTAssertTrue(state.allows(report, at: at(10, 15, 9), calendar: utc))
        XCTAssertFalse(state.allows(report, at: at(10, 15, 19), calendar: utc))
        XCTAssertTrue(state.allows(laundry, at: at(10, 15, 19), calendar: utc))
    }

    func testNextChange() {
        let state = sample()
        XCTAssertEqual(state.nextWorkChange(after: wednesday10am, calendar: utc), at(10, 14, 17))
        XCTAssertEqual(state.nextWorkChange(after: at(10, 16, 17, 30), calendar: utc), at(10, 19, 8), "Friday evening → Monday")
    }

    // MARK: Saved files

    func testOldFilesLoadWithTheDefaults() throws {
        let old = #"{"tasks":[{"id":"a","title":"Old task"}]}"#.data(using: .utf8)!
        let state = try JSONDecoder().decode(PlannerState.self, from: old)
        XCTAssertEqual(state.workLife, WorkLifeSettings())
        XCTAssertNil(state.tasks[0].area)
        XCTAssertEqual(state.area(of: state.tasks[0]), .personal)
    }

    func testSettingsRoundTrip() throws {
        var state = sample()
        state.workLife.window = WorkWindow(days: [1, 3], start: 7 * 60, end: 15 * 60 + 30)
        state.workLife.filter = .work
        let copy = try JSONDecoder().decode(PlannerState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(copy.workLife, state.workLife)
        XCTAssertEqual(copy.task("Expenses")?.area, .work)
    }
}
