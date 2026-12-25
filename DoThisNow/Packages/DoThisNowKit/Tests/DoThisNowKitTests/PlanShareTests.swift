import XCTest
@testable import DoThisNowKit

/// "Share my plan": what goes on the page, and her replies coming back.
/// Today is Wednesday, Oct 14 2026.
final class PlanShareTests: XCTestCase {
    private let secret = "00112233445566778899aabbccddeeff"

    private func sample() -> PlannerState {
        var state = PlannerState()
        state.tasks = [
            makeTask("Porch light", tier: 2),
            makeTask("Gutters") { $0.deadline = day(10, 14) },
            makeTask("Laundry", tier: 4),
            makeTask("Finished") { $0.done = true },
        ]
        state.blocks = [TimeBlock(ref: SourceRef(.app, "Porch light"), title: "Old name", day: day(10, 14), start: 14 * 60, minutes: 45)]
        return state
    }

    private func reply(_ text: String, item: String = "i1", id: String = "r1", at: Date = wednesday10am,
                       kind: PlanBox.Kind = .reply) throws -> SealedReply {
        let data = try JSONEncoder().encode(PlanReply(item: item, text: text))
        return SealedReply(id: id, at: at.timeIntervalSince1970, box: try PlanBox.seal(data, kind, secret: secret))
    }

    /// `state` with today's ticked rows shared.
    private func shared(_ state: PlannerState) -> PlannerState {
        let planner = engine(state)
        var state = state
        state.sharedPlans = [planner.sharePlan(.today, rows: planner.shareRows(.today).filter(\.picked), message: "", secret: secret).plan]
        return state
    }

    // MARK: Days

    func testRangesCoverTheRightDays() {
        XCTAssertEqual(ShareRange.today.days(from: day(10, 14), calendar: utc), [day(10, 14)])
        XCTAssertEqual(ShareRange.tomorrow.days(from: day(10, 31), calendar: utc), [day(11, 1)])
        XCTAssertEqual(ShareRange.week.days(from: day(10, 14), calendar: utc).last, day(10, 18), "The week ends on Sunday")
        XCTAssertEqual(ShareRange.week.days(from: day(10, 14), calendar: utc).count, 5)
        XCTAssertEqual(ShareRange.weekend.days(from: day(10, 14), calendar: utc), [day(10, 17), day(10, 18)])
        XCTAssertEqual(ShareRange.weekend.days(from: day(10, 17), calendar: utc), [day(10, 17), day(10, 18)], "On Saturday")
        XCTAssertEqual(ShareRange.weekend.days(from: day(10, 18), calendar: utc), [day(10, 18)], "On Sunday")
        XCTAssertEqual(ShareRange.week.days(from: day(10, 18), calendar: utc), [day(10, 18)])
    }

    // MARK: Choosing

    func testPlannedAndDueTasksStartTickedAndTheRestDoNot() {
        let rows = engine(sample()).shareRows(.today)
        XCTAssertEqual(rows.map(\.title), ["Porch light", "Gutters", "Laundry"], "A finished task isn't offered")
        XCTAssertEqual(rows.map(\.picked), [true, true, false])
        XCTAssertEqual(rows[0].start, 14 * 60)
        XCTAssertNil(rows[1].start)
        XCTAssertNil(rows[2].day)
    }

    func testQueuedTasksAreOfferedOnTheirDayOnce() {
        var state = sample()
        state.sendToDay(SourceRef(.app, "Gutters"), day(10, 14), today: day(10, 14))
        XCTAssertEqual(engine(state).shareRows(.today).filter { $0.title == "Gutters" }.count, 1)
        state.sendToDay(SourceRef(.app, "Laundry"), day(10, 17), today: day(10, 14))
        let weekend = engine(state).shareRows(.weekend)
        XCTAssertEqual(weekend.first?.title, "Laundry")
        XCTAssertEqual(weekend.first?.picked, true)
    }

    func testWorkTasksAndRoutinesAreNeverTickedForYou() {
        var state = sample()
        state.updateTask("Porch light") { $0.area = .work }
        state.blocks.append(TimeBlock(ref: SourceRef(.inbox, Engine.routinePrefix + "a-b"), title: "Shower", day: day(10, 14), start: 420, minutes: 10))
        let rows = engine(state).shareRows(.today)
        XCTAssertEqual(rows.first { $0.title == "Shower" }?.picked, false)
        XCTAssertNotEqual(rows.first { $0.title == "Porch light" }?.picked, true)
    }

    // MARK: The page

    func testOnlyTitlesDaysAndTimesLeaveThePhone() throws {
        var state = sample()
        state.updateTask("Porch light") { $0.notes = "secret note" }
        let planner = engine(state)
        let rows = planner.shareRows(.today)
        let (page, plan) = planner.sharePlan(.today, rows: rows, message: "  Hi  ", secret: secret)
        XCTAssertEqual(page.heading, "My plan for today")
        XCTAssertEqual(page.message, "Hi")
        XCTAssertEqual(page.days.map(\.name), ["Wednesday, Oct 14", "Also on my list"])
        XCTAssertEqual(page.days[0].items.map(\.title), ["Porch light", "Gutters"])
        XCTAssertTrue(page.days[0].items[0].when.hasSuffix(" · 45m"))
        XCTAssertTrue(page.days[0].items[0].when.hasPrefix("2:00"))
        XCTAssertEqual(page.days[0].items[1].when, "")
        XCTAssertEqual(page.days.flatMap(\.items).map(\.id), ["i1", "i2", "i3"])
        XCTAssertEqual(plan.items.map(\.ref.id), ["Porch light", "Gutters", "Laundry"])
        let sent = String(decoding: try JSONEncoder().encode(page), as: UTF8.self)
        XCTAssertFalse(sent.contains("secret note"))
        XCTAssertFalse(sent.contains("tier"))
    }

    func testThePageClosesADayAfterThePlanEnds() {
        let planner = engine(sample())
        func closes(_ range: ShareRange) -> Date { planner.sharePlan(range, rows: [], message: "").plan.expires }
        XCTAssertEqual(closes(.today), day(10, 16).startDate(calendar: utc))
        XCTAssertEqual(closes(.weekend), day(10, 20).startDate(calendar: utc))
        // The website turns away anything more than 16 days ahead.
        XCTAssertLessThan(closes(.week).timeIntervalSince(wednesday10am), 16 * 86_400)
    }

    func testTheLinkKeepsTheSecretAfterTheHash() {
        let plan = shared(sample()).sharedPlans[0]
        XCTAssertEqual(plan.link(page: URL(string: "https://example.com/plan/")!).absoluteString, "https://example.com/plan/#" + secret)
        XCTAssertFalse(plan.id.contains(secret))
        XCTAssertEqual(PlanBox.newSecret().count, 32)
        XCTAssertNotEqual(PlanBox.newSecret(), PlanBox.newSecret())
    }

    // MARK: Locks

    /// Made by `web/plan/box.js`, so the page and the app can read each other.
    func testABoxFromTheWebPageOpens() throws {
        XCTAssertEqual(PlanBox.id(for: secret), "10d606999e003843cf2f8ccfad815275")
        let box = "sy/QeOnw6nFG0lfYNFBKLjYL0hySdh3q6F4VWNdjHYGxRvdBymOh9UjgmtNiskXDfju9Wy+h8gSvqz6g6rHwBbFBeAn9t6TcnO///8zUNQ=="
        let reply = try JSONDecoder().decode(PlanReply.self, from: PlanBox.open(box, .reply, secret: secret))
        XCTAssertEqual(reply.item, "i1")
        XCTAssertEqual(reply.text, "Gutters first, please ❤️")
        XCTAssertThrowsError(try PlanBox.open(box, .plan, secret: secret), "A reply can't pass as a plan")
        XCTAssertThrowsError(try PlanBox.open(box, .reply, secret: String(repeating: "0", count: 32)))
    }

    // MARK: Replies

    func testAReplyBecomesANoteOnItsTaskAndWaitsForYou() throws {
        var state = shared(sample())
        let added = state.takeReplies([try reply(" Do this one first ")], for: state.sharedPlans[0].id)
        XCTAssertEqual(added.count, 1)
        XCTAssertEqual(state.task("Porch light")?.comments.map(\.text), ["Do this one first"])
        XCTAssertEqual(state.task("Porch light")?.tier, 2, "Her words never change a priority on their own")
        XCTAssertEqual(state.task("Porch light")?.notes, "")
        let waiting = state.pendingSuggestions[0]
        XCTAssertEqual(waiting.from, "From my wife")
        XCTAssertEqual(waiting.at, wednesday10am)
        XCTAssertEqual(waiting.text, "Do this one first")

        XCTAssertTrue(state.takeReplies([try reply("Do this one first")], for: state.sharedPlans[0].id).isEmpty)
        XCTAssertEqual(state.suggestions.count, 1, "The same reply is only taken once")
    }

    func testKeepNoThanksAndChangingThePriority() throws {
        var state = shared(sample())
        state.takeReplies([try reply("One", id: "a"), try reply("Two", id: "b"), try reply("Three", id: "c")], for: state.sharedPlans[0].id)
        XCTAssertEqual(state.suggestions.count, 3, "Each reply is answered by itself")
        func waiting(_ text: String) -> String { state.suggestions.first { $0.text == text }!.id }

        state.approveSuggestion(waiting("One"))
        state.denySuggestion(waiting("Two"))
        state.adjustSuggestion(waiting("Three"), tier: 1)
        XCTAssertEqual(state.task("Porch light")?.comments.map(\.text), ["One", "Three"])
        XCTAssertEqual(state.task("Porch light")?.tier, 1)
        XCTAssertTrue(state.suggestions.isEmpty)
    }

    func testAReplyToSomethingFinishedStillShows() throws {
        var state = shared(sample())
        state.updateTask("Porch light") { $0.done = true }
        state.takeReplies([try reply("Leave it on a timer")], for: state.sharedPlans[0].id)
        state.pruneSuggestions()
        XCTAssertEqual(state.pendingSuggestions.map(\.title), ["Porch light"])
        state.tasks.removeAll()
        XCTAssertEqual(state.scoped(at: wednesday10am, calendar: utc).pendingSuggestions.count, 1)
    }

    func testAReplyToAnInboxItemJoinsItsNotes() throws {
        var state = PlannerState()
        state.inboxItems = [InboxItem(id: "call", title: "Call the dentist", notes: "Ask about Tuesday", created: daysAgo(1))]
        state.blocks = [TimeBlock(ref: SourceRef(.inbox, "call"), title: "Call the dentist", day: day(10, 14), start: 600, minutes: 10)]
        state = shared(state)
        state.takeReplies([try reply("Mornings only")], for: state.sharedPlans[0].id)
        state.approveSuggestion(state.suggestions[0].id)
        XCTAssertEqual(state.inboxItems[0].notes, "Ask about Tuesday\nFrom my wife: Mornings only")
    }

    func testDamagedOrStrayRepliesAreSkippedForGood() throws {
        var state = shared(sample())
        let id = state.sharedPlans[0].id
        let bad = [SealedReply(id: "x", at: 0, box: "AAAA"), try reply("Wrong kind", id: "y", kind: .plan),
                   try reply("No such item", item: "i99", id: "z"), try reply("   ", id: "w")]
        XCTAssertTrue(state.takeReplies(bad, for: id).isEmpty)
        XCTAssertEqual(state.sharedPlans[0].seen.count, 4)
        XCTAssertTrue(state.takeReplies([try reply("Hi")], for: "another plan").isEmpty)
        state.takeReplies([try reply(String(repeating: "a", count: 5000))], for: id)
        XCTAssertEqual(state.suggestions[0].text.count, 1000)
    }

    /// Changes in a shared Reminders list keep their own note.
    func testARemindersNoteAndAReplyStaySeparate() throws {
        var state = PlannerState()
        state.inbox.reminders.on = true
        state.inbox.listLabels = ["house": "From my wife"]
        func sync(_ notes: String) {
            state.syncReminders([SourceTask(ref: SourceRef(.reminders, "g"), title: "Gutters", notes: notes, listID: "house", listName: "house")],
                                now: wednesday10am, calendar: utc)
        }
        sync("")
        let id = state.tasks[0].id
        state.blocks = [TimeBlock(ref: SourceRef(.app, id), title: "Gutters", day: day(10, 14), start: 600, minutes: 10)]
        state = shared(state)
        state.takeReplies([try reply("From the page")], for: state.sharedPlans[0].id)
        sync("From the list")
        XCTAssertEqual(Set(state.suggestions.map(\.text)), ["From the page", "From the list"])
        XCTAssertEqual(state.tasks[0].comments.map(\.text), ["From the page"], "A reminder's notes don't overwrite her reply")
    }

    // MARK: Saving

    func testItAllSavesAndOldFilesOpen() throws {
        var state = shared(sample())
        state.takeReplies([try reply("Hi")], for: state.sharedPlans[0].id)
        XCTAssertEqual(try JSONDecoder().decode(PlannerState.self, from: JSONEncoder().encode(state)), state)
        let old = try JSONDecoder().decode(PlannerState.self, from: Data(#"{"tasks":[{"id":"a","title":"A"}],"suggestions":[{"id":"s","taskID":"a"}]}"#.utf8))
        XCTAssertTrue(old.sharedPlans.isEmpty)
        XCTAssertTrue(old.tasks[0].comments.isEmpty)
        XCTAssertFalse(old.suggestions[0].isReply)
    }

    func testPlansAreForgottenOnceRepliesCannotArrive() {
        var state = shared(sample())
        let closes = state.sharedPlans[0].expires
        state.prune(now: closes.addingTimeInterval(13 * 86_400), calendar: utc)
        XCTAssertEqual(state.sharedPlans.count, 1)
        state.prune(now: closes.addingTimeInterval(15 * 86_400), calendar: utc)
        XCTAssertTrue(state.sharedPlans.isEmpty)
    }
}
