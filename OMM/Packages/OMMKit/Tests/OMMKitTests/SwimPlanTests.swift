import XCTest
@testable import OMMKit

final class SwimPlanTests: XCTestCase {
    func testSteadyAndIntervalsAddUpToTheTimePicked() {
        for minutes in SwimPlan.minutesRange {
            XCTAssertEqual(SwimPlan(name: "", parts: SwimPlan.steadyParts(minutes: minutes)).totalSeconds, minutes * 60)
            let intervals = SwimPlan(name: "", parts: SwimPlan.intervalParts(minutes: minutes))
            XCTAssertEqual(intervals.totalSeconds, minutes * 60, "\(minutes) minutes")
            XCTAssertTrue(intervals.parts.allSatisfy { $0.seconds > 0 })
        }
    }

    func testDistanceIsTimedFromThePace() {
        let parts = SwimPlan.distanceParts(laps: 40, secondsPerLap: 45)
        XCTAssertEqual(parts.map(\.line), ["Easy 4 laps", "Steady 32 laps", "Cool down, easy 4 laps"])
        XCTAssertEqual(parts.reduce(0) { $0 + $1.seconds }, 40 * 45)
        XCTAssertEqual(SwimPlan.distanceParts(laps: 4, secondsPerLap: 60).count, 1)
    }

    func testCallsForTheBuiltInSwim() {
        let cues = SwimPlan.steady30.cues()
        XCTAssertEqual(cues.first, IntervalCue(at: 0, text: "Warm up, nice and easy. 3 minutes.", sound: .change))
        XCTAssertTrue(cues.contains(IntervalCue(at: 170, text: "10 seconds. Next, steady laps.", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 180, text: "Steady laps. 24 minutes.", sound: .change)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 900, text: "Halfway, 15 minutes left.", sound: .voice)))
        XCTAssertTrue(cues.contains(IntervalCue(at: 1200, text: "10 minutes left.", sound: .voice)))
        XCTAssertEqual(cues.filter { $0.text.hasPrefix("15 minutes") }.count, 0, "Halfway already said it")
        XCTAssertEqual(cues.last?.at, 1800)
    }

    func testCallsNeverTalkOverEachOther() {
        for minutes in SwimPlan.minutesRange {
            for parts in [SwimPlan.steadyParts(minutes: minutes), SwimPlan.intervalParts(minutes: minutes)] {
                let times = SwimPlan(name: "", parts: parts).cues().map(\.at)
                for (a, b) in zip(times, times.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(b - a, 8, "\(minutes) minutes")
                }
            }
        }
    }

    func testLeadInComesBeforeTheFirstCall() {
        let cues = SwimPlan.steady30.cues(lead: 10)
        XCTAssertEqual(cues.prefix(4).map(\.at), [-10, -3, -2, -1])
        XCTAssertEqual(cues.first?.text, "Starting in 10 seconds.")
    }

    func testCheckInsCanBeTurnedOff() {
        var plan = SwimPlan.steady30
        plan.checkInMinutes = 0
        XCTAssertEqual(plan.cues().filter { $0.text.hasSuffix("left.") }.map(\.text), ["Halfway, 15 minutes left."])
    }

    func testPosition() {
        let plan = SwimPlan.steady30
        XCTAssertEqual(plan.position(at: 0), .init(index: 0, start: 0, end: 180))
        XCTAssertEqual(plan.position(at: 180)?.index, 1)
        XCTAssertNil(plan.position(at: 1800))
    }
}
