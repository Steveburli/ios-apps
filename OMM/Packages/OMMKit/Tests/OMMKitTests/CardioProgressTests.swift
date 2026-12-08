import XCTest
@testable import OMMKit

final class IntervalTests: XCTestCase {
    func testNorwegianFourByFour() {
        let plan = IntervalPlan.norwegian4x4
        XCTAssertEqual(plan.segments.count, 8)
        XCTAssertEqual(plan.totalSeconds, 28 * 60)
        XCTAssertEqual(plan.segments.map(\.kind), [.hard, .easy, .hard, .easy, .hard, .easy, .hard, .easy])
        XCTAssertEqual(plan.segment(at: 0)?.kind, .hard)
        XCTAssertEqual(plan.segment(at: 239)?.round, 1)
        XCTAssertEqual(plan.segment(at: 240)?.kind, .easy)
        XCTAssertEqual(plan.segment(at: 420)?.round, 2)
        XCTAssertNil(plan.segment(at: plan.totalSeconds))
    }

    func testWarmUpAndCoolDown() {
        let plan = IntervalPlan(name: "Test", warmUp: 120, hard: 30, easy: 30, rounds: 2, coolDown: 60)
        XCTAssertEqual(plan.segments.map(\.kind), [.warmUp, .hard, .easy, .hard, .easy, .coolDown])
        XCTAssertEqual(plan.totalSeconds, 120 + 120 + 60)
        XCTAssertEqual(plan.segments.last?.start, 240)
    }

    func testCuesForFourByFour() {
        let cues = IntervalCue.cues(for: .norwegian4x4)
        XCTAssertEqual(cues.first?.text, "Round 1 of 4. Run hard, 4 minutes.")
        XCTAssertEqual(cues.first?.sound, .change)
        XCTAssertTrue(cues.contains(IntervalCue(at: 120, text: "Halfway.", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 210, text: "30 seconds left.", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 230, text: "10 seconds. Next, jog.", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 237, text: "3", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 240, text: "Jog, 3 minutes.", sound: .change)))
        XCTAssertEqual(cues.last, IntervalCue(at: 28 * 60, text: "Done. Great work.", sound: .change))
        XCTAssertEqual(cues.map(\.at), cues.map(\.at).sorted())
    }

    func testShortPartsSkipExtraCues() {
        let plan = IntervalPlan(name: "Tabata-ish", hard: 20, easy: 10, rounds: 1)
        let cues = IntervalCue.cues(for: plan)
        XCTAssertFalse(cues.contains { $0.text == "Halfway." })
        XCTAssertFalse(cues.contains { $0.text == "30 seconds left." })
        XCTAssertTrue(cues.contains { $0.at == 10 && $0.text == "10 seconds. Next, easy." })
    }

    func testSpokenLength() {
        XCTAssertEqual(IntervalPlan.spokenLength(240), "4 minutes")
        XCTAssertEqual(IntervalPlan.spokenLength(90), "1 minute 30 seconds")
        XCTAssertEqual(IntervalPlan.spokenLength(30), "30 seconds")
        XCTAssertEqual(IntervalPlan.shortLength(90), "1:30")
    }

    func testPlansRoundTrip() throws {
        let plans = [IntervalPlan.norwegian4x4, IntervalPlan.newCustom()]
        let data = try JSONEncoder().encode(plans)
        XCTAssertEqual(try JSONDecoder().decode([IntervalPlan].self, from: data), plans)
    }
}

final class CardioProgressTests: XCTestCase {
    private let swim = CardioActivity.named("Swimming")!
    private let run = CardioActivity.named("Outdoor Run")!
    private let walk = CardioActivity.noEquipment[0]
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ n: Int) -> Date { start.addingTimeInterval(Double(n) * 86_400) }

    func testNoGoalWithoutHistory() {
        XCTAssertNil(CardioLog().goal(for: swim))
    }

    func testFirstGoalGoesUpAboutFivePercent() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Swimming", date: day(0), minutes: 30, amount: 20))
        XCTAssertEqual(log.goal(for: swim)?.target, 21)
        log.add(CardioEntry(activity: "Swimming", date: day(1), minutes: 30, amount: 40, goal: 21))
        XCTAssertEqual(log.goal(for: swim)?.target, 42)
    }

    func testMilesStepAtLeastATenth() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Outdoor Run", date: day(0), minutes: 15, amount: 1.5))
        let goal = log.goal(for: run)
        XCTAssertEqual(goal?.target ?? 0, 1.6, accuracy: 0.0001)
        XCTAssertEqual(goal?.text, "1.5 mi last time, try 1.6")
    }

    func testMissedGoalStaysTheSame() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Swimming", date: day(0), minutes: 30, amount: 20))
        log.add(CardioEntry(activity: "Swimming", date: day(2), minutes: 30, amount: 19, goal: 21))
        let goal = log.goal(for: swim)
        XCTAssertEqual(goal?.target, 21)
        XCTAssertEqual(goal?.raised, false)
        // A third session that misses again still doesn't raise it.
        log.add(CardioEntry(activity: "Swimming", date: day(4), minutes: 30, amount: 20, goal: 21))
        XCTAssertEqual(log.goal(for: swim)?.target, 21)
        // Hitting it raises it from what was done.
        log.add(CardioEntry(activity: "Swimming", date: day(6), minutes: 30, amount: 21, goal: 21))
        XCTAssertEqual(log.goal(for: swim)?.target, 22)
    }

    func testBlankAmountIsSkipped() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Swimming", date: day(0), minutes: 30, amount: 20))
        log.add(CardioEntry(activity: "Swimming", date: day(1), minutes: 25, amount: nil, goal: 21))
        XCTAssertEqual(log.goal(for: swim)?.target, 21)
    }

    func testMinutesOnlyActivitiesUseMinutes() {
        var log = CardioLog()
        log.add(CardioEntry(activity: walk.name, date: day(0), minutes: 9))
        XCTAssertEqual(log.goal(for: walk)?.target, 10)
        XCTAssertEqual(log.goal(for: walk)?.measure, .minutes)
    }

    func testWinsThisWeek() {
        var log = CardioLog()
        log.add(CardioEntry(activity: "Swimming", date: day(0), minutes: 30, amount: 20))
        log.add(CardioEntry(activity: "Swimming", date: day(5), minutes: 30, amount: 22))
        log.add(CardioEntry(activity: "Outdoor Run", date: day(1), minutes: 15, amount: 2))
        log.add(CardioEntry(activity: "Outdoor Run", date: day(6), minutes: 15, amount: 1.8))
        let wins = log.wins(now: day(7))
        XCTAssertEqual(wins.map(\.text), ["swim +2 laps"])
        XCTAssertTrue(log.wins(now: day(20)).isEmpty)
    }

    func testLiftWinsAndLine() {
        let now = day(3)
        let win = GoingUp.liftWin(key: "Mid|Bench Press (Barbell)", old: "135", new: "140", date: now)
        XCTAssertEqual(win?.text, "Bench Press +5 lb")
        XCTAssertNil(GoingUp.liftWin(key: "Mid|Bench Press (Barbell)", old: "140", new: "135", date: now))
        XCTAssertNil(GoingUp.liftWin(key: "Mid|Bench Press (Barbell)", old: nil, new: "135", date: now))
        let line = GoingUp.line(lifts: [win!], cardio: [ProgressWin(date: day(2), text: "swim +2 laps")], now: now)
        XCTAssertEqual(line, "Bench Press +5 lb, swim +2 laps this week")
        XCTAssertNil(GoingUp.line(lifts: [], cardio: [], now: now))
    }

    func testEveryActivityIsKnown() {
        for name in Cardio.noEquipment + Cardio.gym {
            XCTAssertNotNil(CardioActivity.named(name), name)
        }
        XCTAssertEqual(Set(CardioActivity.all.map(\.name)).count, CardioActivity.all.count)
    }
}
