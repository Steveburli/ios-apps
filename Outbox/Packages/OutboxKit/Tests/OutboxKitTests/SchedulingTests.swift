import XCTest
@testable import OutboxKit

final class SchedulingTests: XCTestCase {
    func testQuietHoursAcrossMidnight() {
        let q = QuietHours.standard // 9 PM to 8 AM
        XCTAssertTrue(q.contains(date(2026, 12, 13, 21), calendar: cal))
        XCTAssertTrue(q.contains(date(2026, 12, 13, 23, 30), calendar: cal))
        XCTAssertTrue(q.contains(date(2026, 12, 13, 7, 59), calendar: cal))
        XCTAssertFalse(q.contains(date(2026, 12, 13, 8), calendar: cal))
        XCTAssertFalse(q.contains(date(2026, 12, 13, 20, 59), calendar: cal))
    }

    func testQuietHoursWithinADay() {
        let q = QuietHours(start: TimeOfDay(hour: 13), end: TimeOfDay(hour: 14))
        XCTAssertTrue(q.contains(date(2026, 12, 13, 13, 30), calendar: cal))
        XCTAssertFalse(q.contains(date(2026, 12, 13, 14), calendar: cal))
        XCTAssertEqual(q.adjust(date(2026, 12, 13, 13, 30), calendar: cal), date(2026, 12, 13, 14))
    }

    func testAdjustMovesToMorning() {
        let q = QuietHours.standard
        XCTAssertEqual(q.adjust(date(2026, 12, 13, 22), calendar: cal), date(2026, 12, 14, 8))
        XCTAssertEqual(q.adjust(date(2026, 12, 14, 6), calendar: cal), date(2026, 12, 14, 8))
        XCTAssertEqual(q.adjust(date(2026, 12, 14, 10), calendar: cal), date(2026, 12, 14, 10))
        let off = QuietHours(start: TimeOfDay(hour: 8), end: TimeOfDay(hour: 8))
        XCTAssertEqual(off.adjust(date(2026, 12, 13, 23), calendar: cal), date(2026, 12, 13, 23))
    }

    func testQuickPicksOnSundayNoon() {
        let picks = Scheduler.quickPicks(now: now, calendar: cal)
        XCTAssertEqual(picks.map(\.title), ["Tonight 7 PM", "Tomorrow 9 AM", "Saturday 10 AM"])
        XCTAssertEqual(picks.map(\.date), [date(2026, 12, 13, 19), date(2026, 12, 14, 9), date(2026, 12, 19, 10)])
    }

    func testTonightDropsWhenPast() {
        let picks = Scheduler.quickPicks(now: date(2026, 12, 13, 19, 30), calendar: cal)
        XCTAssertEqual(picks.map(\.kind), [.tomorrow, .saturday])
    }

    func testSaturdayItself() {
        // Saturday at 9 AM: Saturday 10 AM is today.
        let early = Scheduler.quickPicks(now: date(2026, 12, 19, 9), calendar: cal)
        XCTAssertEqual(early.first { $0.kind == .saturday }?.date, date(2026, 12, 19, 10))
        XCTAssertEqual(early.first { $0.kind == .saturday }?.title, "Today 10 AM")
        // Saturday at 11 AM: next Saturday.
        let late = Scheduler.quickPicks(now: date(2026, 12, 19, 11), calendar: cal)
        XCTAssertEqual(late.first { $0.kind == .saturday }?.date, date(2026, 12, 26, 10))
    }

    func testFridayTomorrowAndSaturdayAreDifferent() {
        // Friday: tomorrow 9 AM is Saturday, Saturday 10 AM is still offered.
        let picks = Scheduler.quickPicks(now: date(2026, 12, 18, 12), calendar: cal)
        XCTAssertEqual(picks.map(\.date), [date(2026, 12, 18, 19), date(2026, 12, 19, 9), date(2026, 12, 19, 10)])
    }

    func testQuickPicksRespectQuietHours() {
        // Quiet from 6 PM: "tonight 7 PM" moves to 8 AM tomorrow; tomorrow 9 AM stays.
        let quiet = QuietHours(start: TimeOfDay(hour: 18), end: TimeOfDay(hour: 8))
        let picks = Scheduler.quickPicks(now: now, quiet: quiet, calendar: cal)
        XCTAssertEqual(picks.first?.date, date(2026, 12, 14, 8))
        XCTAssertEqual(picks.first?.movedForQuietHours, true)
        XCTAssertEqual(picks.first?.title, "Tomorrow 8 AM")
    }

    func testDuplicatePicksDropped() {
        let quiet = QuietHours(start: TimeOfDay(hour: 18), end: TimeOfDay(hour: 9))
        let picks = Scheduler.quickPicks(now: now, quiet: quiet, calendar: cal)
        // Tonight moves to tomorrow 9 AM, the same as Tomorrow 9 AM: only one stays.
        XCTAssertEqual(picks.count, 2)
    }
}

final class PromptTests: XCTestCase {
    let context = DraftContext(type: .followUp, firstNames: ["Sam"], followUpNotes: ["interview at Acme"], draft: "hey how did it go")

    func testPromptsHoldOnlyThisDraft() {
        let prompt = DraftPrompts.openers(context)
        XCTAssertTrue(prompt.contains("To: Sam."))
        XCTAssertTrue(prompt.contains("- interview at Acme"))
        XCTAssertTrue(prompt.contains("hey how did it go"))
        XCTAssertTrue(prompt.contains("under 25 words"))
        XCTAssertTrue(prompt.contains("Don't use emoji."))
    }

    func testEmojiAllowedWhenDraftHasThem() {
        var c = context
        c.draft = "happy birthday 🎉"
        XCTAssertTrue(DraftPrompts.rewrite(c, style: .warmer).contains("Emoji are fine"))
    }

    func testReviewLeansToSend() {
        XCTAssertTrue(DraftPrompts.review(context).contains("Lean strongly toward yes"))
    }

    func testCleanRewrite() {
        XCTAssertEqual(DraftPrompts.cleanRewrite("\"Hey Sam!\""), "Hey Sam!")
        XCTAssertEqual(DraftPrompts.cleanRewrite("Rewrite: “Hey!”"), "Hey!")
        XCTAssertEqual(DraftPrompts.cleanOpeners(["A", "a", "", "B", "C", "D"]), ["A", "B", "C"])
    }

    func testSendCheckDropsEmptySuggestion() {
        XCTAssertNil(SendCheckResult(ok: true, suggestion: "  ").suggestion)
    }
}
