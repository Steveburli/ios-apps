import XCTest
@testable import OutboxKit

/// A fixed calendar so the tests don't depend on the machine's time zone.
let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}()

func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// Sunday, December 13, 2026 at noon.
let now = date(2026, 12, 13)

func person(_ name: String = "Sam Rivera", cadence: Cadence = .monthly, closeness: Closeness = .good,
            lastReached: Date? = nil, created: Date = date(2026, 1, 1), birthday: MonthDay? = nil,
            snoozedUntil: Date? = nil, followUps: [FollowUpInfo] = [], drafts: [DraftInfo] = []) -> PersonInfo {
    PersonInfo(name: name, cadence: cadence, closeness: closeness, birthday: birthday,
               lastReachedAt: lastReached, createdAt: created, snoozedUntil: snoozedUntil,
               followUps: followUps, drafts: drafts)
}

final class RankingTests: XCTestCase {
    func testRecentContactScoresZero() {
        let r = Ranker.score(person(lastReached: date(2026, 12, 1)), now: now, calendar: cal)
        // 12 days of a 30-day cadence is 0.4, under the 0.8 threshold.
        XCTAssertEqual(r.score, 0)
        XCTAssertTrue(r.contributions.isEmpty)
        XCTAssertEqual(r.reasonText, "Nothing due")
    }

    func testOverdueCountsOnlyAboveThreshold() {
        // 24 days of 30 is exactly 0.8: not counted.
        XCTAssertEqual(Ranker.score(person(closeness: .warm, lastReached: date(2026, 11, 19)), now: now, calendar: cal).score, 0)
        // 25 days of 30 is 0.833, counted in full.
        let r = Ranker.score(person(closeness: .warm, lastReached: date(2026, 11, 18)), now: now, calendar: cal)
        XCTAssertEqual(r.score, 25.0 / 30.0, accuracy: 0.0001)
    }

    func testClosenessWeights() {
        let last = date(2026, 11, 13) // 30 days: ratio 1.0
        XCTAssertEqual(Ranker.score(person(closeness: .inner, lastReached: last), now: now, calendar: cal).score, 1.5, accuracy: 0.0001)
        XCTAssertEqual(Ranker.score(person(closeness: .good, lastReached: last), now: now, calendar: cal).score, 1.2, accuracy: 0.0001)
        XCTAssertEqual(Ranker.score(person(closeness: .warm, lastReached: last), now: now, calendar: cal).score, 1.0, accuracy: 0.0001)
    }

    func testOverdueReasonText() {
        let r = Ranker.score(person(cadence: .weekly, lastReached: date(2026, 11, 22)), now: now, calendar: cal)
        XCTAssertEqual(r.reasonText, "3 weeks since you checked in")
        let added = Ranker.score(person(cadence: .weekly, lastReached: nil, created: date(2026, 12, 3)), now: now, calendar: cal)
        XCTAssertEqual(added.reasonText, "10 days since you added them")
    }

    func testBirthdayPoints() {
        let today = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 13)), now: now, calendar: cal)
        XCTAssertEqual(today.score, 3.0)
        XCTAssertEqual(today.reasonText, "Birthday today")

        let tomorrow = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 14)), now: now, calendar: cal)
        XCTAssertEqual(tomorrow.score, 2.0)
        XCTAssertEqual(tomorrow.reasonText, "Birthday tomorrow")

        // Wednesday the 16th is three days away.
        let wednesday = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 16)), now: now, calendar: cal)
        XCTAssertEqual(wednesday.score, 2.0)
        XCTAssertEqual(wednesday.reasonText, "Birthday Wednesday")

        let tooFar = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 17)), now: now, calendar: cal)
        XCTAssertEqual(tooFar.score, 0)

        // Yesterday's birthday is a year away now.
        let past = Ranker.score(person(lastReached: now, birthday: MonthDay(month: 12, day: 12)), now: now, calendar: cal)
        XCTAssertEqual(past.score, 0)
    }

    func testBirthdayAcrossNewYear() {
        let r = Ranker.score(person(lastReached: date(2026, 12, 30), birthday: MonthDay(month: 1, day: 2)),
                             now: date(2026, 12, 30), calendar: cal)
        XCTAssertEqual(r.score, 2.0)
        XCTAssertEqual(r.reasonText, "Birthday Saturday")
    }

    func testLeapDayBirthdayFallsOnFeb28() {
        XCTAssertEqual(MonthDay(month: 2, day: 29).daysUntil(from: date(2027, 2, 28), calendar: cal), 0)
        XCTAssertEqual(MonthDay(month: 2, day: 29).daysUntil(from: date(2028, 2, 28), calendar: cal), 1)
    }

    func testFollowUpTodayOrTomorrow() {
        let interview = FollowUpInfo(text: "ask how the interview went", dueDate: date(2026, 12, 14, 9))
        let r = Ranker.score(person(lastReached: now, followUps: [interview]), now: now, calendar: cal)
        XCTAssertEqual(r.score, 1.5)
        XCTAssertEqual(r.reasonText, "Ask how the interview went")

        let later = FollowUpInfo(text: "move", dueDate: date(2026, 12, 15))
        XCTAssertEqual(Ranker.score(person(lastReached: now, followUps: [later]), now: now, calendar: cal).score, 0)

        let done = FollowUpInfo(text: "move", dueDate: date(2026, 12, 13), done: true)
        XCTAssertEqual(Ranker.score(person(lastReached: now, followUps: [done]), now: now, calendar: cal).score, 0)

        let undated = FollowUpInfo(text: "move")
        XCTAssertEqual(Ranker.score(person(lastReached: now, followUps: [undated]), now: now, calendar: cal).score, 0)
    }

    func testOnlyOneFollowUpCounts() {
        let a = FollowUpInfo(text: "second", dueDate: date(2026, 12, 14))
        let b = FollowUpInfo(text: "first", dueDate: date(2026, 12, 13))
        let r = Ranker.score(person(lastReached: now, followUps: [a, b]), now: now, calendar: cal)
        XCTAssertEqual(r.score, 1.5)
        XCTAssertEqual(r.reasonText, "First")
    }

    func testReadyDraftAfterTwoDays() {
        let tuesday = date(2026, 12, 8, 18) // five days ago
        let r = Ranker.score(person(lastReached: now, drafts: [DraftInfo(status: .ready, readySince: tuesday)]), now: now, calendar: cal)
        XCTAssertEqual(r.score, 1.0)
        XCTAssertEqual(r.reasonText, "Ready since Tuesday. Send it?")

        let yesterday = DraftInfo(status: .ready, readySince: date(2026, 12, 12))
        XCTAssertEqual(Ranker.score(person(lastReached: now, drafts: [yesterday]), now: now, calendar: cal).score, 0)

        let plainDraft = DraftInfo(status: .draft, readySince: tuesday)
        XCTAssertEqual(Ranker.score(person(lastReached: now, drafts: [plainDraft]), now: now, calendar: cal).score, 0)
    }

    func testMissedSchedule() {
        let missed = DraftInfo(status: .scheduled, scheduledAt: date(2026, 12, 13, 9))
        let r = Ranker.score(person(lastReached: now, drafts: [missed]), now: now, calendar: cal)
        XCTAssertEqual(r.score, 1.5)
        XCTAssertEqual(r.reasonText, "Was due at 9 AM")

        let upcoming = DraftInfo(status: .scheduled, scheduledAt: date(2026, 12, 13, 19))
        XCTAssertEqual(Ranker.score(person(lastReached: now, drafts: [upcoming]), now: now, calendar: cal).score, 0)

        let sent = DraftInfo(status: .sent, scheduledAt: date(2026, 12, 13, 9))
        XCTAssertEqual(Ranker.score(person(lastReached: now, drafts: [sent]), now: now, calendar: cal).score, 0)
    }

    func testContributionsAddAndBiggestExplains() {
        // Two months overdue as an inner friend (2.0 × 1.5 = 3.0) beats a birthday in 2 days (2.0).
        let p = person(cadence: .monthly, closeness: .inner, lastReached: date(2026, 10, 14),
                       birthday: MonthDay(month: 12, day: 15))
        let r = Ranker.score(p, now: now, calendar: cal)
        XCTAssertEqual(r.score, 60.0 / 30.0 * 1.5 + 2.0, accuracy: 0.0001)
        XCTAssertEqual(r.reasonText, "2 months since you checked in")
        XCTAssertEqual(r.contributions.count, 2)
    }

    func testTiesPreferBirthdayOverOverdue() {
        // 50 days monthly as warm is 1.667; make overdue exactly 2.0 to tie a birthday: 60 days warm.
        let p = person(cadence: .monthly, closeness: .warm, lastReached: date(2026, 10, 14), birthday: MonthDay(month: 12, day: 14))
        let r = Ranker.score(p, now: now, calendar: cal)
        XCTAssertEqual(r.reasonText, "Birthday tomorrow")
    }

    func testTodayFiltersSnoozedAndZeroAndSorts() {
        let overdue = person("Alex", cadence: .weekly, closeness: .inner, lastReached: date(2026, 11, 29))
        let snoozed = person("Blake", cadence: .weekly, lastReached: date(2026, 10, 1), snoozedUntil: date(2026, 12, 14))
        let snoozeOver = person("Casey", cadence: .weekly, closeness: .warm, lastReached: date(2026, 12, 4), snoozedUntil: date(2026, 12, 12))
        let fine = person("Dana", lastReached: date(2026, 12, 12))
        let list = Ranker.today([fine, snoozeOver, snoozed, overdue], now: now, calendar: cal)
        XCTAssertEqual(list.map(\.name), ["Alex", "Casey"])

        let everyone = Ranker.all([fine, snoozeOver, snoozed, overdue], now: now, calendar: cal)
        XCTAssertEqual(everyone.count, 4)
        XCTAssertTrue(everyone.first { $0.name == "Blake" }!.isSnoozed)
        XCTAssertEqual(everyone.last?.name, "Dana")
    }

    func testTodayLimit() {
        let people = (0..<8).map { person("P\($0)", cadence: .weekly, lastReached: date(2026, 11, 1 + $0)) }
        XCTAssertEqual(Ranker.today(people, now: now, calendar: cal).count, 5)
        XCTAssertEqual(Ranker.today(people, now: now, calendar: cal, limit: 3).map(\.name), ["P0", "P1", "P2"])
    }
}
