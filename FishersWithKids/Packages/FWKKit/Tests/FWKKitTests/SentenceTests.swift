import XCTest
@testable import FWKKit

final class SentenceTests: XCTestCase {
    func testTheWholeSentence() {
        let q = query([.grade, .toddler], what: .category(.playground), when: .tomorrow)
        XCTAssertEqual(Sentence.text(q),
                       "I want to take my toddler and grade-schooler to a playground tomorrow starting from Fishers")
    }

    func testBlanks() {
        let parts = Sentence.parts(who: [], what: nil, when: nil, origin: nil)
        XCTAssertEqual(parts.filter { !$0.filled }.compactMap(\.slot), [.who, .what, .when, .place])
    }

    func testThreeKids() {
        XCTAssertEqual(Sentence.whoPhrase([.teen, .baby, .preschool]), "baby, preschooler and teen")
    }

    func testAPastDateBecomesToday() {
        let old = When.custom(day: date(2026, 1, 1), part: .morning)
        XCTAssertEqual(old.current(now: saturday), .today)
    }

    func testWeekend() {
        let days = { (now: Date) in When.weekend.slots(now: now).map { LocalTime.calendar.component(.day, from: $0.start) } }
        XCTAssertEqual(days(date(2026, 6, 10, 8)), [13, 14])
        XCTAssertEqual(days(date(2026, 6, 14, 8)), [14])
        XCTAssertEqual(days(date(2026, 6, 14, 21)), [20, 21])
    }
}
