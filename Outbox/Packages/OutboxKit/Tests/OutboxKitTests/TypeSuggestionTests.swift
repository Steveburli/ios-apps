import XCTest
@testable import OutboxKit

final class TypeSuggestionTests: XCTestCase {
    func testBirthday() {
        let r = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 13)), now: now, calendar: cal)
        XCTAssertEqual(r.suggestedType, .birthday)
        XCTAssertEqual(r.hint, "Birthday: wish them a happy birthday.")
    }

    func testDatedFollowUp() {
        let move = FollowUpInfo(text: "Ask how the move went", dueDate: now)
        let r = Ranker.score(person(lastReached: now, followUps: [move]), now: now, calendar: cal)
        XCTAssertEqual(r.suggestedType, .followUp)
        XCTAssertEqual(r.hint, "Follow-up: ask how the move went.")
    }

    func testGoodNewsFollowUpIsCongrats() {
        let job = FollowUpInfo(text: "Started the new job", dueDate: now, isGoodNews: true)
        let r = Ranker.score(person(lastReached: now, followUps: [job]), now: now, calendar: cal)
        XCTAssertEqual(r.suggestedType, .congrats)
        XCTAssertEqual(r.hint, "Congrats: started the new job.")
    }

    func testOverdueIsCheckIn() {
        let r = Ranker.score(person(cadence: .weekly, lastReached: date(2026, 12, 3)), now: now, calendar: cal)
        XCTAssertEqual(r.suggestedType, .checkIn)
        XCTAssertEqual(r.hint, "Check in: it's been 10 days. A quick hello is plenty.")
    }

    func testMoreThanTwiceOverdueIsMakePlan() {
        // Exactly 2× is still a check-in.
        XCTAssertEqual(TypeSuggester.suggest(from: [.overdue(days: 14, ratio: 2.0, neverReached: false)]), .checkIn)
        XCTAssertEqual(TypeSuggester.suggest(from: [.overdue(days: 15, ratio: 15.0 / 7, neverReached: false)]), .makePlan)
    }

    func testReadyAndMissedLookPastToNextReason() {
        let reasons: [Reason] = [.missedSchedule(at: now), .readyDraft(since: now),
                                 .followUp(text: "x", isGoodNews: false, due: now)]
        XCTAssertEqual(TypeSuggester.suggest(from: reasons), .followUp)
        XCTAssertEqual(TypeSuggester.suggest(from: [.readyDraft(since: now)]), .checkIn)
        XCTAssertEqual(TypeSuggester.suggest(from: []), .checkIn)
    }

    func testTopReasonDecides() {
        // Birthday on the day (3.0) outweighs a follow-up (1.5): birthday wins.
        let p = person(lastReached: now, birthday: MonthDay(month: 12, day: 13),
                       followUps: [FollowUpInfo(text: "the move", dueDate: now)])
        XCTAssertEqual(Ranker.score(p, now: now, calendar: cal).suggestedType, .birthday)
    }

    func testHintKeepsNamesAndI() {
        XCTAssertEqual(TextBits.lowerFirst("I owe him a call"), "I owe him a call")
        XCTAssertEqual(TextBits.lowerFirst("NYC trip"), "NYC trip")
        XCTAssertEqual(TextBits.lowerFirst("Ask about Rome"), "ask about Rome")
        XCTAssertEqual(TextBits.withPeriod("done?"), "done?")
    }
}

final class PhrasesTests: XCTestCase {
    func testTimes() {
        XCTAssertEqual(Phrases.time(hour: 19, minute: 0), "7 PM")
        XCTAssertEqual(Phrases.time(hour: 0, minute: 0), "12 AM")
        XCTAssertEqual(Phrases.time(hour: 12, minute: 5), "12:05 PM")
        XCTAssertEqual(Phrases.time(hour: 9, minute: 30), "9:30 AM")
    }

    func testSpans() {
        XCTAssertEqual(Phrases.span(days: 1), "a day")
        XCTAssertEqual(Phrases.span(days: 13), "13 days")
        XCTAssertEqual(Phrases.span(days: 14), "2 weeks")
        XCTAssertEqual(Phrases.span(days: 59), "8 weeks")
        XCTAssertEqual(Phrases.span(days: 90), "3 months")
        XCTAssertEqual(Phrases.span(days: 400), "over a year")
    }

    func testWasDueAndWhen() {
        XCTAssertEqual(Phrases.wasDue(date(2026, 12, 12, 19), now: now, calendar: cal), "Was due yesterday at 7 PM")
        XCTAssertEqual(Phrases.wasDue(date(2026, 12, 8, 19), now: now, calendar: cal), "Was due Tuesday at 7 PM")
        XCTAssertEqual(Phrases.when(date(2026, 12, 13, 19), now: now, calendar: cal), "Tonight at 7 PM")
        XCTAssertEqual(Phrases.when(date(2026, 12, 14, 9), now: now, calendar: cal), "Tomorrow at 9 AM")
        XCTAssertEqual(Phrases.when(date(2026, 12, 19, 10), now: now, calendar: cal), "Saturday at 10 AM")
        XCTAssertEqual(Phrases.when(date(2027, 1, 19, 10), now: now, calendar: cal), "Jan 19 at 10 AM")
    }

    func testFirstLineAndNames() {
        XCTAssertEqual(TextBits.firstLine("\n  Hey Sam!  \nHow are you?"), "Hey Sam!")
        XCTAssertEqual(TextBits.firstLine(String(repeating: "a", count: 100), limit: 10), "aaaaaaaaa…")
        XCTAssertEqual(TextBits.firstName("Sam Rivera"), "Sam")
        XCTAssertEqual(TextBits.names(["Sam", "Jo", "Lee"]), "Sam, Jo and Lee")
    }
}
