import XCTest
@testable import OMMKit

/// A workout in progress survives the app being closed.
final class SavedWorkoutTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func saved(index: Int = 3, finished: Bool = false) -> SavedWorkout {
        SavedWorkout(groupKeys: ["Front", "Hams", "Oblique"], durationMinutes: 12, index: index, isFinished: finished,
                     rest: .init(endsAt: now.addingTimeInterval(200), total: 240, base: 225, paced: false),
                     restAdjustment: 15, plannedWeights: ["Hams|Kettlebell Swings": "35"],
                     chosenExercises: ["Hams": "Kettlebell Swings"],
                     loggedReps: ["Hams|Kettlebell Swings": ["12", "", ""]], savedAt: now)
    }

    func testRoundTrip() throws {
        let copy = try JSONDecoder().decode(SavedWorkout.self, from: JSONEncoder().encode(saved()))
        XCTAssertEqual(copy, saved())
        XCTAssertEqual(copy.plan, WorkoutPlan(groupKeys: ["Front", "Hams", "Oblique"], durationMinutes: 12))
    }

    func testOfferedForADayOrAWeekWhenOnlyWeightsAreLeft() {
        XCTAssertTrue(saved().canResume(now: now.addingTimeInterval(8 * 3600)))
        XCTAssertFalse(saved().canResume(now: now.addingTimeInterval(25 * 3600)))
        XCTAssertTrue(saved(index: 8, finished: true).canResume(now: now.addingTimeInterval(3 * 86_400)))
        XCTAssertFalse(saved(index: 8, finished: true).canResume(now: now.addingTimeInterval(8 * 86_400)))
    }

    func testRejectsWhatItCannotShow() {
        XCTAssertFalse(saved(index: 9).canResume(now: now))
        XCTAssertFalse(saved(index: -1).canResume(now: now))
        var unknown = saved()
        unknown.groupKeys = ["Front", "Nope"]
        XCTAssertFalse(unknown.canResume(now: now))
        var badReps = saved()
        badReps.loggedReps = ["Hams|Kettlebell Swings": ["12"]]
        XCTAssertFalse(badReps.canResume(now: now))
    }
}
