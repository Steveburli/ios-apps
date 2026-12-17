import XCTest
@testable import DoThisNowKit

final class SunlightTests: XCTestCase {
    let today = day(10, 14)

    func testOutsideActivityIsMadeOnceAndStaysDeleted() {
        var state = PlannerState()
        let id = state.ensureOutsideActivity()
        XCTAssertEqual(state.activities.map(\.name), ["Outside"])
        XCTAssertEqual(state.ensureOutsideActivity(), id)
        state.deleteActivity(id)
        state.ensureOutsideActivity()
        XCTAssertTrue(state.activities.isEmpty, "a deleted Outside activity isn't brought back on its own")
        state.ensureOutsideActivity(force: true)
        XCTAssertEqual(state.activities.count, 1)
    }

    func testMinutesCountTimingsRunningTimerAndTicks() {
        var state = PlannerState()
        let id = state.ensureOutsideActivity()
        state.timings.append(Timing(activityID: id, title: "Outside", start: wednesday10am.addingTimeInterval(-3600), seconds: 600))
        state.timings.append(Timing(activityID: id, title: "Outside", start: daysAgo(1), seconds: 1200))
        state.running = RunningTimer(activityID: id, title: "Outside", startedAt: wednesday10am.addingTimeInterval(-300))
        state.logOutside(minutes: 20, on: today)
        XCTAssertEqual(state.outsideMinutes(on: today, now: wednesday10am, calendar: utc), 10 + 5 + 20)
        XCTAssertEqual(state.outsideMinutes(on: day(10, 13), now: wednesday10am, calendar: utc), 20)
        XCTAssertTrue(state.outsideRunning)
    }

    func testStreakKeepsGoingUntilTodayIsOver() {
        var state = PlannerState()
        state.logOutside(minutes: 10, on: day(10, 13))
        state.logOutside(minutes: 10, on: day(10, 12))
        XCTAssertEqual(state.sunStreak(today: today, now: wednesday10am, calendar: utc), 2)
        state.logOutside(minutes: 10, on: today)
        XCTAssertEqual(state.sunStreak(today: today, now: wednesday10am, calendar: utc), 3)
        let week = state.sunWeek(today: today, now: wednesday10am, calendar: utc)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.last?.day, today)
        XCTAssertEqual(week.filter(\.counts).count, 3)
    }

    func testReminderOnlyBeforeYouGoOut() {
        var state = PlannerState()
        state.settings.sunRemindAt = 12 * 60
        XCTAssertNotNil(state.sunReminder(on: today, now: wednesday10am, calendar: utc))
        state.logOutside(minutes: 10, on: today)
        XCTAssertNil(state.sunReminder(on: today, now: wednesday10am, calendar: utc))
        state.settings.sunRemind = false
        XCTAssertNil(state.sunReminder(on: day(10, 15), now: wednesday10am, calendar: utc))
    }
}

final class RawCaptureTests: XCTestCase {
    func testCaptureThenConfirmMakesATask() {
        var state = PlannerState()
        XCTAssertNil(state.captureRaw("   ", at: wednesday10am))
        let raw = state.captureRaw(" do the dishes ", at: wednesday10am)!
        XCTAssertEqual(raw.text, "do the dishes")
        XCTAssertTrue(state.tasks.isEmpty, "raw tasks don't reach Now until confirmed")
        let task = state.confirmRaw(raw.id, title: "Do the dishes", minutes: 20, tier: 2, at: wednesday10am)
        XCTAssertEqual(task?.tier, 2)
        XCTAssertEqual(task?.estimate, 20)
        XCTAssertTrue(state.rawTasks.isEmpty)
        XCTAssertEqual(state.tasks.count, 1)
    }

    func testGuessUsesHistoryAndSimilarTasks() {
        var state = PlannerState()
        state.tasks = [makeTask("Do the dishes", tier: 2), makeTask("Call the plumber", tier: 1)]
        for minutes in [18.0, 20, 22] {
            state.timings.append(Timing(title: "dishes", start: daysAgo(1), seconds: minutes * 60))
        }
        let guess = state.guess(for: "dishes")
        XCTAssertEqual(guess.minutes, 20)
        XCTAssertEqual(guess.tier, 2)
        XCTAssertEqual(state.guess(for: "call plumber again").tier, 1)
        let none = state.guess(for: "Paint the fence")
        XCTAssertEqual(none.tier, 3)
        XCTAssertEqual(none.tierWhy, "Medium to start")
    }
}

final class NoteImportTests: XCTestCase {
    func testParserStripsBulletsNumbersAndBoxes() {
        let lines = NoteParser.lines("Groceries:\n- Milk\n  • Eggs\n☐ Call mom\n1. Pay rent\n2) Book flights\n\n-5 degrees out")
        XCTAssertEqual(lines.map(\.text), ["Groceries", "Milk", "Eggs", "Call mom", "Pay rent", "Book flights", "-5 degrees out"])
        XCTAssertTrue(lines[0].looksLikeHeading)
        XCTAssertEqual(lines[2].depth, 1)
    }

    func testRepasteUpdatesAddsAndOffersToFinish() {
        var state = PlannerState()
        let first = NoteParser.lines("- Milk\n- Eggs\n- Call mom")
        let id = state.applyNoteImport(first, into: nil, label: "From my wife", finish: [], at: wednesday10am)
        XCTAssertEqual(state.tasks.count, 3)
        XCTAssertEqual(state.listLabel(for: state.tasks[0]), "From my wife")

        let second = NoteParser.lines("- milk\n- Call mom\n- Bread")
        let plan = state.planNoteImport(second, into: id)
        XCTAssertEqual(plan.new.map(\.text), ["Bread"])
        XCTAssertEqual(plan.kept.count, 2)
        XCTAssertEqual(plan.gone.map(\.title), ["Eggs"])

        state.applyNoteImport(plan.kept + plan.new, into: id, label: "From my wife", finish: plan.gone.map(\.id), at: wednesday10am)
        XCTAssertEqual(state.activeTasks.map(\.title).sorted(), ["Bread", "Call mom", "milk"])
        XCTAssertEqual(state.noteSources.count, 1)
        XCTAssertNil(state.noteDue(now: wednesday10am))
        XCTAssertNotNil(state.noteDue(now: wednesday10am.addingTimeInterval(4 * 86_400)))
    }
}

final class StageTests: XCTestCase {
    func testSleepAndWorkStagesAndClashes() {
        var state = PlannerState()
        state.settings.wake = 7 * 60
        state.settings.bed = 23 * 60
        state.settings.work.on = true
        state.settings.work.days = [1, 2, 3, 4, 5]
        state.settings.work.start = 8 * 60
        state.settings.work.end = 17 * 60
        let wed = day(10, 14)
        XCTAssertEqual(state.stageSpans(on: wed, calendar: utc).map(\.id), ["sleep-morning", "work", "sleep-night"])
        XCTAssertEqual(state.stageSpans(on: day(10, 17), calendar: utc).map(\.id), ["sleep-morning", "sleep-night"])

        state.blocks = [
            TimeBlock(id: "early", ref: SourceRef(.inbox, "a"), title: "Run", day: wed, start: 6 * 60 + 30, minutes: 45),
            TimeBlock(id: "late", ref: SourceRef(.inbox, "b"), title: "Movie", day: wed, start: 22 * 60, minutes: 120),
            TimeBlock(id: "ok", ref: SourceRef(.inbox, "c"), title: "Dinner", day: wed, start: 18 * 60, minutes: 60),
        ]
        let clashes = state.stageClashes(on: wed, calendar: utc)
        XCTAssertEqual(clashes.map(\.blockID), ["early", "late"])
        XCTAssertEqual(clashes[0].after, 7 * 60)
        XCTAssertEqual(clashes[1].before, 21 * 60)
        state.acceptClash(clashes[1].id)
        XCTAssertEqual(state.stageClashes(on: wed, calendar: utc).map(\.blockID), ["early"])
    }

    func testHandAddedStageRepeatsOnWeekdays() {
        var state = PlannerState()
        state.settings.wake = 0
        state.settings.bed = 1440
        state.settings.work.on = false
        state.saveStage(Stage(kind: .travel, name: "Drive to Mom's", day: nil, weekdays: [3], start: 600, end: 660))
        XCTAssertEqual(state.stageSpans(on: day(10, 14), calendar: utc).map(\.title), ["Drive to Mom's"])
        XCTAssertTrue(state.stageSpans(on: day(10, 15), calendar: utc).isEmpty)
    }
}

final class RoutineTests: XCTestCase {
    func testRoutineMovesAsOneAndShrinks() {
        var state = PlannerState()
        let routine = Routine(name: "Morning", steps: [ChainStep(title: "Wake up", minutes: 10),
                                                       ChainStep(title: "Get ready", minutes: 20),
                                                       ChainStep(title: "Walk", minutes: 30)])
        state.saveRoutine(routine)
        let chainID = state.placeRoutine(routine.id, on: day(10, 14), at: 420)!
        XCTAssertEqual(state.chain(chainID).map(\.start), [420, 430, 450])

        let middle = state.chain(chainID)[1].id
        state.moveChain(of: middle, to: 500)
        XCTAssertEqual(state.chain(chainID).map(\.start), [490, 500, 520])

        state.removeFromChain(middle)
        XCTAssertEqual(state.chain(chainID).map(\.title), ["Wake up", "Walk"])
        XCTAssertEqual(state.chain(chainID).map(\.start), [490, 500])
    }

    func testLinkBlocksPacksThemBackToBack() {
        var state = PlannerState()
        state.blocks = [
            TimeBlock(id: "b", ref: SourceRef(.inbox, "b"), title: "Eat", day: day(10, 14), start: 500, minutes: 15),
            TimeBlock(id: "a", ref: SourceRef(.inbox, "a"), title: "Shower", day: day(10, 14), start: 420, minutes: 15),
        ]
        let chainID = state.linkBlocks(["a", "b"], name: "Morning")!
        XCTAssertEqual(state.chain(chainID).map(\.id), ["a", "b"])
        XCTAssertEqual(state.chain(chainID).map(\.start), [420, 435])
    }
}

final class PlanTomorrowTests: XCTestCase {
    func testMatchupsPairSameTierAndStopAtTheLimit() {
        let tasks = [makeTask("a", tier: 2), makeTask("b", tier: 2), makeTask("c", tier: 3), makeTask("d", tier: 2)]
        XCTAssertEqual(PlanTomorrow.matchups(tasks).map(\.id), ["a|b"])
        let many = (0..<20).map { makeTask("t\($0)", tier: 3) }
        XCTAssertEqual(PlanTomorrow.matchups(many).count, PlanTomorrow.matchupLimit)
        XCTAssertEqual(PlanTomorrow.promote(1), 1)
        XCTAssertEqual(PlanTomorrow.promote(3), 2)
    }

    func testAutoFitFillsGapsInOrder() {
        let gaps = [TimeSpan(start: 540, end: 600), TimeSpan(start: 700, end: 760)]
        let result = PlanTomorrow.autoFit([("a", 45), ("b", 30), ("c", 15), ("d", 90)], gaps: gaps)
        XCTAssertEqual(result.placed.map(\.taskID), ["a", "b", "c"])
        XCTAssertEqual(result.placed.map(\.start), [540, 700, 585])
        XCTAssertEqual(result.leftOver, ["d"])
    }
}

final class SunPlanTests: XCTestCase {
    let indianapolis = Coordinate(latitude: 39.7684, longitude: -86.1581)
    let today = day(10, 14)

    func at(_ hour: Int, _ minute: Int = 0, month: Int = 10, day: Int = 14) -> Date {
        utc.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    func homeState() -> PlannerState {
        var state = PlannerState()
        state.placeTimers.places.append(WatchedPlace(id: "home", name: "Home", coordinate: indianapolis))
        return state
    }

    func testSunriseAndSunsetMatchPublishedTimes() {
        // Indianapolis, June 21 2026: 6:16 AM and 9:16 PM EDT.
        let june = SunTimes.on(day(6, 21), at: indianapolis)!
        XCTAssertEqual(june.sunrise.timeIntervalSince1970, at(10, 16, month: 6, day: 21).timeIntervalSince1970, accuracy: 180)
        XCTAssertEqual(june.sunset.timeIntervalSince1970, at(1, 16, month: 6, day: 22).timeIntervalSince1970, accuracy: 180)
        // December 21: about 9 hours 21 minutes of daylight.
        let december = SunTimes.on(day(12, 21), at: indianapolis)!
        XCTAssertEqual(december.sunset.timeIntervalSince(december.sunrise) / 60, 561, accuracy: 5)
        // Far north in winter the Sun doesn't rise.
        XCTAssertNil(SunTimes.on(day(12, 21), at: Coordinate(latitude: 78.2, longitude: 15.6)))
    }

    func testWatchAndTimerDontDoubleCountAndGuessesNeedAYes() {
        var state = homeState()
        state.logOutside(minutes: 20, on: today)
        state.sunlight.watch[today.key] = 25
        XCTAssertEqual(state.outsideMinutes(on: today, now: at(12), calendar: utc), 25)
        state.sunlight.watch[today.key] = 10
        XCTAssertEqual(state.outsideMinutes(on: today, now: at(12), calendar: utc), 20, "your own minutes count when the Watch saw less")

        state.sunCrossed(placeID: "home", .leave, at: at(14), calendar: utc)
        state.sunCrossed(placeID: "home", .arrive, at: at(15), calendar: utc)
        let guess = state.openSunGuesses(now: at(15)).first!
        XCTAssertEqual(guess.minutes, 60)
        XCTAssertEqual(state.outsideMinutes(on: today, now: at(15), calendar: utc), 20, "an unanswered guess doesn't count")
        state.answerSunGuess(guess.id, minutes: 40)
        XCTAssertEqual(state.outsideMinutes(on: today, now: at(15), calendar: utc), 60)
        XCTAssertTrue(state.openSunGuesses(now: at(15)).isEmpty)
    }

    func testAwayGuessesSkipShortTripsAndTheDark() {
        var state = homeState()
        state.sunCrossed(placeID: "home", .leave, at: at(14), calendar: utc)
        state.sunCrossed(placeID: "home", .arrive, at: at(14, 5), calendar: utc)
        XCTAssertTrue(state.sunlight.guesses.isEmpty, "a 5-minute trip isn't offered")
        // Sunset in Indianapolis on Oct 14 is about 22:56 UTC.
        state.sunCrossed(placeID: "home", .leave, at: at(23, 30), calendar: utc)
        state.sunCrossed(placeID: "home", .arrive, at: at(23, 59), calendar: utc)
        XCTAssertTrue(state.sunlight.guesses.isEmpty, "time away after dark isn't offered")
        state.sunCrossed(placeID: "elsewhere", .leave, at: at(15), calendar: utc)
        XCTAssertNil(state.sunlight.awaySince, "only home starts an away stretch")
    }

    func testMorningAlertOnlyBeforeAnyDaylight() {
        var state = PlannerState()
        XCTAssertEqual(state.morningSunAlert(on: today, now: at(7), calendar: utc), at(10))
        XCTAssertNil(state.morningSunAlert(on: today, now: at(11), calendar: utc), "past the cut-off")
        state.sunlight.watch[today.key] = 5
        XCTAssertNil(state.morningSunAlert(on: today, now: at(7), calendar: utc))
        state.settings.sunMorning = false
        XCTAssertNil(state.morningSunAlert(on: day(10, 15), now: at(7), calendar: utc))
    }

    func testPaceAlertLeavesTimeBeforeDark() {
        var state = homeState()
        XCTAssertNil(PlannerState().sunPaceAlert(on: today, now: at(10), calendar: utc), "no spot, no sunset")
        let pace = state.sunPaceAlert(on: today, now: at(10), calendar: utc)!
        XCTAssertEqual(pace.need, 30)
        XCTAssertEqual(pace.untilDark, 60)
        state.logOutside(minutes: 20, on: today)
        XCTAssertEqual(state.sunPaceAlert(on: today, now: at(10), calendar: utc)?.need, 10)
        // An unanswered guess doesn't make the alert go away.
        state.sunlight.guesses.append(SunGuess(start: at(8), end: at(9)))
        XCTAssertEqual(state.sunPaceAlert(on: today, now: at(10), calendar: utc)?.need, 10)
        state.logOutside(minutes: 10, on: today)
        XCTAssertNil(state.sunPaceAlert(on: today, now: at(10), calendar: utc))
    }
}
