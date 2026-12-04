import XCTest
@testable import DoThisNowKit

/// Gaps between meetings, and what fits in them ("use this gap").
final class GapTests: XCTestCase {
    private func meeting(_ title: String, _ start: Int, _ end: Int, on date: CalendarDay = day(10, 14)) -> Meeting {
        Meeting(id: title, title: title, day: date, start: start, end: end, calendar: "Alignops")
    }

    private func withMeetings(_ meetings: [Meeting]) -> PlannerState {
        var state = PlannerState()
        state.settings.dinner = .none
        state.meetingSettings.on = true
        state.meetings = meetings
        return state
    }

    private func spans(_ gaps: [MeetingGap]) -> [[Int]] {
        gaps.map { [$0.start, $0.end] }
    }

    // MARK: Finding gaps

    func testGapsSitBetweenMeetings() {
        let state = withMeetings([meeting("Standup", 540, 555), meeting("Review", 580, 640), meeting("1:1", 700, 730)])
        let gaps = state.meetingGaps(on: day(10, 14))
        XCTAssertEqual(spans(gaps), [[555, 580], [640, 700]])
        XCTAssertEqual(gaps.map(\.minutes), [25, 60])
        XCTAssertEqual(gaps[0].after, "Standup")
        XCTAssertEqual(gaps[0].next, "Review")
    }

    func testNoGapAfterTheLastMeetingOrBeforeTheFirst() {
        let state = withMeetings([meeting("Only one", 600, 630)])
        XCTAssertEqual(state.meetingGaps(on: day(10, 14)), [])
    }

    func testBackToBackMeetingsLeaveNoGap() {
        let state = withMeetings([meeting("A", 540, 600), meeting("B", 600, 660)])
        XCTAssertEqual(state.meetingGaps(on: day(10, 14)), [])
    }

    func testShortGapsAreSkippedAndTheCutoffChanges() {
        var state = withMeetings([meeting("A", 540, 600), meeting("B", 604, 630), meeting("C", 640, 700)])
        // 4 minutes is under the 5-minute default; 10 minutes is kept.
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14))), [[630, 640]])
        state.meetingSettings.minGap = 15
        XCTAssertEqual(state.meetingGaps(on: day(10, 14)), [])
        state.meetingSettings.minGap = 1
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14))), [[600, 604], [630, 640]])
        // A caller can ask for its own cutoff.
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14), minMinutes: 5)), [[630, 640]])
    }

    func testExactlyTheCutoffCounts() {
        let state = withMeetings([meeting("A", 540, 600), meeting("B", 605, 630)])
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14))), [[600, 605]])
    }

    func testOverlappingMeetingsAreOneBusyStretch() {
        // "Long" runs past "Short", so the gap opens when "Long" ends.
        let state = withMeetings([meeting("Long", 540, 660), meeting("Short", 570, 600), meeting("Next", 690, 720)])
        let gaps = state.meetingGaps(on: day(10, 14))
        XCTAssertEqual(spans(gaps), [[660, 690]])
        XCTAssertEqual(gaps[0].after, "Long")
    }

    func testMeetingsOutOfOrderStillWork() {
        let state = withMeetings([meeting("Late", 700, 730), meeting("Early", 540, 600)])
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14))), [[600, 700]])
    }

    func testOtherDaysAndMeetingsOffGiveNothing() {
        var state = withMeetings([meeting("A", 540, 600), meeting("B", 630, 660, on: day(10, 15))])
        XCTAssertEqual(state.meetingGaps(on: day(10, 14)), [])
        state.meetings.append(meeting("C", 700, 720))
        XCTAssertEqual(spans(state.meetingGaps(on: day(10, 14))), [[600, 700]])
        state.meetingSettings.on = false
        XCTAssertEqual(state.meetingGaps(on: day(10, 14)), [])
    }

    func testMinutesLeftCountsFromNowInsideTheGap() {
        let gap = MeetingGap(day: day(10, 14), start: 600, end: 625, after: "A", next: "B")
        XCTAssertEqual(gap.minutesLeft(at: 590), 25)
        XCTAssertEqual(gap.minutesLeft(at: 610), 15)
        XCTAssertEqual(gap.minutesLeft(at: 610.4), 14)
        XCTAssertEqual(gap.minutesLeft(at: 700), 0)
    }

    // MARK: Which gaps get a notification

    func testUpcomingGapsAreTheOnesThatHaveNotStarted() {
        // It's 10:00 on the 14th.
        let state = withMeetings([
            meeting("A", 540, 570), meeting("B", 600, 630),   // gap 9:30–10:00 has started: no notice
            meeting("C", 660, 690),                            // gap 10:30–11:00
            meeting("D", 540, 600, on: day(10, 15)), meeting("E", 620, 660, on: day(10, 15)),
            meeting("F", 540, 600, on: day(10, 16)), meeting("G", 620, 660, on: day(10, 16)),
        ])
        let gaps = state.upcomingGaps(from: wednesday10am, calendar: utc)
        XCTAssertEqual(gaps.map(\.id), ["2026-10-14@630", "2026-10-15@600"])
        XCTAssertEqual(state.upcomingGaps(from: wednesday10am, days: 3, calendar: utc).count, 3)
        XCTAssertEqual(state.upcomingGaps(from: wednesday10am, days: 3, limit: 1, calendar: utc).count, 1)
    }

    func testNoNoticesWhenTurnedOff() {
        var state = withMeetings([meeting("A", 600, 630), meeting("B", 660, 690)])
        XCTAssertEqual(state.upcomingGaps(from: wednesday10am, calendar: utc).count, 1)
        state.meetingSettings.gapNotices = false
        XCTAssertEqual(state.upcomingGaps(from: wednesday10am, calendar: utc), [])
    }

    func testTheNoticeFiresWhenTheMeetingEnds() {
        let state = withMeetings([meeting("A", 600, 630), meeting("B", 655, 690)])
        let gap = state.upcomingGaps(from: wednesday10am, calendar: utc)[0]
        XCTAssertEqual(gap.startDate(calendar: utc), wednesday10am.addingTimeInterval(30 * 60))
        XCTAssertEqual(gap.endDate(calendar: utc), wednesday10am.addingTimeInterval(55 * 60))
    }

    func testCurrentGap() {
        let state = withMeetings([meeting("A", 540, 590), meeting("B", 620, 650)])
        XCTAssertEqual(state.currentGap(at: wednesday10am, calendar: utc)?.id, "2026-10-14@590")
        XCTAssertNil(state.currentGap(at: wednesday10am.addingTimeInterval(30 * 60), calendar: utc))
    }

    func testSettingsDecodeWithDefaults() throws {
        let old = try JSONDecoder().decode(MeetingSettings.self, from: Data(#"{"on":true}"#.utf8))
        XCTAssertTrue(old.gapNotices)
        XCTAssertEqual(old.minGap, 5)
        var settings = MeetingSettings()
        settings.gapNotices = false
        settings.minGap = 12
        let back = try JSONDecoder().decode(MeetingSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(back, settings)
    }

    // MARK: What fits

    func testOnlyTasksThatCanBeFinishedFitAndBestComeFirst() {
        var state = PlannerState()
        state.tasks = [
            makeTask("Email Sam", tier: 2, estimate: 10),
            makeTask("Write report", tier: 1, estimate: 90),
            makeTask("File receipts", tier: 3, estimate: 20),
            makeTask("Top little thing", tier: 1, estimate: 15),
        ]
        let fits = engine(state).tasksThatFit(minutes: 25)
        XCTAssertEqual(fits.map(\.title), ["Top little thing", "Email Sam", "File receipts"])
        XCTAssertEqual(fits.map(\.minutes), [15, 10, 20])
        XCTAssertTrue(fits.allSatisfy(\.finish))
    }

    func testTimeAlreadySpentShrinksWhatsLeft() {
        var state = PlannerState()
        state.tasks = [makeTask("Big job", estimate: 60) { $0.spent = 45 }]
        XCTAssertEqual(engine(state).tasksThatFit(minutes: 15).map(\.minutes), [15])
    }

    func testTrackTimingsBeatTheEstimate() {
        var state = PlannerState()
        state.tasks = [makeTask("Empty the dishwasher", estimate: 30)]
        for daysBack in 1...3 {
            state.timings.append(Timing(title: "Empty the dishwasher", start: daysAgo(Double(daysBack)), seconds: 8 * 60))
        }
        let fits = engine(state).tasksThatFit(minutes: 10)
        XCTAssertEqual(fits.map(\.title), ["Empty the dishwasher"])
        XCTAssertEqual(fits.first?.minutes, 8)
    }

    func testWeeklyGoalsFitWhenOneBlockDoes() {
        var state = PlannerState()
        state.tasks = [makeTask("Practice guitar", .recurring) { $0.weekly = 120; $0.minBlock = 20; $0.maxSession = 30 }]
        XCTAssertEqual(engine(state).tasksThatFit(minutes: 15), [])
        let fits = engine(state).tasksThatFit(minutes: 25)
        XCTAssertEqual(fits.map(\.minutes), [25])
        XCTAssertFalse(fits[0].finish)
        XCTAssertEqual(engine(state).tasksThatFit(minutes: 60).first?.minutes, 30)
    }

    func testErrandsSnoozedAndDoneTasksAreLeftOut() {
        var state = PlannerState()
        state.tasks = [
            makeTask("Post office", .errand, estimate: 10),
            makeTask("Snoozed", estimate: 10) { $0.snoozeUntil = wednesday10am.addingTimeInterval(3600) },
            makeTask("Done", estimate: 10) { $0.done = true },
            makeTask("Fine", estimate: 10),
        ]
        XCTAssertEqual(engine(state).tasksThatFit(minutes: 30).map(\.title), ["Fine"])
    }

    func testCallersCanNarrowThePool() {
        var state = PlannerState()
        state.tasks = [makeTask("Work thing", places: [.office], estimate: 10), makeTask("Home thing", estimate: 10)]
        let e = engine(state)
        XCTAssertEqual(e.tasksThatFit(minutes: 30, where: { $0.places.contains(.office) }).map(\.title), ["Work thing"])
        var context = NowContext()
        context.place = .office
        XCTAssertEqual(e.tasksThatFit(minutes: 30, context: context).map(\.title), ["Work thing"])
    }

    func testNothingFitsZeroMinutes() {
        var state = PlannerState()
        state.tasks = [makeTask("Tiny", estimate: 5)]
        XCTAssertEqual(engine(state).tasksThatFit(minutes: 0), [])
        XCTAssertEqual(engine(state).restsThatFit(minutes: 0), [])
    }

    func testABreakAndAWalkAlwaysComeFirst() {
        var state = PlannerState()
        state.breaks.ideas = []
        let rests = engine(state).restsThatFit(minutes: 25)
        XCTAssertEqual(rests.map(\.kind), [.breather, .walk])
        XCTAssertEqual(rests.map(\.minutes), [10, 15])
        // In a short gap they shrink to fit.
        XCTAssertEqual(engine(state).restsThatFit(minutes: 6).map(\.minutes), [6, 6])
    }

    func testBreakIdeasThatFitFollowAndYourOwnWalkReplacesThePlainOne() {
        var state = PlannerState()
        state.breaks.ideas = BreakIdea.starters
        let rests = engine(state).restsThatFit(minutes: 20)
        XCTAssertEqual(rests[0].kind, .breather)
        XCTAssertEqual(rests[1].title, "Walk around the park")
        XCTAssertEqual(rests[1].kind, .walk)
        XCTAssertFalse(rests.contains { $0.id == "rest-walk" })
        XCTAssertEqual(rests.dropFirst(2).map(\.title), ["Read a chapter", "Workout", "Meditate", "Make a coffee", "Stretch"])
        // Too short for the park walk: the plain walk is back.
        XCTAssertEqual(engine(state).restsThatFit(minutes: 12)[1].id, "rest-walk")
    }

    func testGapOptionsHoldBoth() {
        var state = PlannerState()
        state.tasks = [makeTask("Email Sam", estimate: 10)]
        let options = engine(state).gapOptions(minutes: 25)
        XCTAssertEqual(options.minutes, 25)
        XCTAssertFalse(options.rests.isEmpty)
        XCTAssertEqual(options.tasks.map(\.title), ["Email Sam"])
    }
}
