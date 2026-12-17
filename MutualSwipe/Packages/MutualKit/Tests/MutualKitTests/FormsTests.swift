import XCTest
@testable import MutualKit

final class FormsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func card(_ title: String, id: String) -> Card {
        Card(id: id, groupID: "g", deckID: "d", draft: CardDraft(title: title), order: 0, createdAt: now)
    }

    func testIdeasAreSplitAndCleaned() {
        let text = """
        - Rooftop dinner
        • Canal kayaks
        2. Food truck night

        rooftop dinner
        1) Indy 500 museum
        """
        XCTAssertEqual(Forms.ideas(in: text), ["Rooftop dinner", "Canal kayaks", "Food truck night", "Indy 500 museum"])
        XCTAssertEqual(Forms.ideas(in: "  \n \n"), [])
    }

    func testIdeaPlanMakesNewCardsAndMatchesExistingOnes() {
        let ideas = FormQuestion(id: "i", kind: .ideas, prompt: "Ideas?")
        let text = FormQuestion(id: "t", kind: .text, prompt: "Notes")
        let plan = Forms.ideaPlan(questions: [text, ideas],
                                  values: ["i": "Canal kayaks\nRooftop dinner\nZoo", "t": "Not an idea"],
                                  alreadyMade: ["zoo"], cards: [card("Rooftop Dinner", id: "c1")])
        XCTAssertEqual(plan.newCards, ["Canal kayaks"])
        XCTAssertEqual(plan.matchingCards, ["c1"])
        XCTAssertEqual(plan.made, ["zoo", "canal kayaks", "rooftop dinner"])

        // Confirming again with the same ideas makes nothing new.
        let again = Forms.ideaPlan(questions: [ideas], values: ["i": "Canal kayaks\nRooftop dinner"],
                                   alreadyMade: plan.made, cards: [card("Rooftop Dinner", id: "c1")])
        XCTAssertEqual(again.newCards, [])
        XCTAssertEqual(again.matchingCards, [])
    }

    func testConfirmingAndFillingInForSomeoneElse() {
        var answers = FormAnswers(groupID: "g", deckID: "d", playerID: "sam", values: ["q": "x"],
                                  filledBy: "alex", updatedAt: now)
        let questions = [FormQuestion(id: "q", kind: .text, prompt: "Flight?")]
        XCTAssertEqual(answers.id, "answer_d_sam")
        XCTAssertTrue(answers.waitingOnConfirm)
        XCTAssertFalse(answers.isConfirmed)
        XCTAssertTrue(Forms.needsAnswers(questions: questions, answers: answers))

        answers.filledBy = "sam"
        answers.confirmedAt = now
        XCTAssertTrue(answers.isConfirmed)
        XCTAssertFalse(answers.waitingOnConfirm)
        XCTAssertFalse(Forms.needsAnswers(questions: questions, answers: answers))

        // Someone else changing them asks for the OK again.
        answers.filledBy = "alex"
        XCTAssertFalse(answers.isConfirmed)
        XCTAssertTrue(Forms.needsAnswers(questions: questions, answers: answers))

        XCTAssertTrue(Forms.needsAnswers(questions: questions, answers: nil))
        XCTAssertFalse(Forms.needsAnswers(questions: [], answers: nil))
    }

    func testQuestionsRoundTripAndClean() throws {
        let question = FormQuestion(id: "q1", kind: .choice, prompt: "  Pace?  ",
                                    options: ["Chill", "", "chill", " Packed "])
        let cleaned = question.cleaned()
        XCTAssertEqual(cleaned?.prompt, "Pace?")
        XCTAssertEqual(cleaned?.options, ["Chill", "Packed"])
        XCTAssertNil(FormQuestion(kind: .text, prompt: "   ").cleaned())
        XCTAssertEqual(FormQuestion(kind: .text, prompt: "Hi", options: ["x"]).cleaned()?.options, [])

        let encoded = try XCTUnwrap(cleaned?.encoded)
        XCTAssertEqual(FormQuestion.decode(encoded), cleaned)
        XCTAssertEqual(QuestionKind(rawValue: "yesno"), .yesNo)
    }

    func testDatesAndDisplay() {
        let day = Forms.dayString(now)
        XCTAssertEqual(day.count, 10)
        XCTAssertEqual(Forms.day(from: day).map(Forms.dayString), day)
        XCTAssertNil(Forms.day(from: "soon"))
        let yesNo = FormQuestion(kind: .yesNo, prompt: "Working?")
        XCTAssertEqual(Forms.display("yes", for: yesNo), "Yes")
        XCTAssertEqual(Forms.display("", for: yesNo), "")
    }

    func testTemplatesGetFreshIDs() {
        let first = FormTemplate.trip.makeQuestions()
        let second = FormTemplate.trip.makeQuestions()
        XCTAssertEqual(first.count, FormTemplate.trip.questions.count)
        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: second.map(\.id)))
        XCTAssertTrue(first.contains { $0.kind == .ideas })
        for template in FormTemplate.all {
            XCTAssertTrue(template.questions.allSatisfy { $0.cleaned() != nil }, template.title)
            XCTAssertTrue(template.questions.filter { $0.kind == .choice }.allSatisfy { $0.options.count >= 2 }, template.title)
        }
    }

    func testBusyTimesRoundTripSortedAndShown() {
        let late = BusyTime(id: "b2", day: "2026-12-31", start: 13 * 60, end: 15 * 60, level: .light, note: " Calls ")
        let early = BusyTime(id: "b1", day: "2026-12-31", start: 9 * 60, end: 12 * 60 + 30, level: .home, note: "Working from home")
        let text = Forms.busyText([late, early])
        XCTAssertEqual(Forms.busyTimes(in: text).map(\.id), ["b1", "b2"])
        let question = FormQuestion(id: "q", kind: .busy, prompt: "When are you busy?")
        let shown = Forms.display(text, for: question).components(separatedBy: "\n")
        XCTAssertEqual(shown.count, 2)
        XCTAssertTrue(shown[0].hasSuffix("9:00 AM–12:30 PM · Can’t leave · Working from home"), shown[0])
        XCTAssertTrue(shown[1].hasSuffix("1:00 PM–3:00 PM · Free here and there · Calls"), shown[1])
    }

    func testBusyTimesHandleEmptyAndOldText() {
        XCTAssertEqual(Forms.busyText([]), "")
        XCTAssertEqual(Forms.busyTimes(in: "Tue 9–5"), [])
        let question = FormQuestion(id: "q", kind: .busy, prompt: "When are you busy?")
        XCTAssertEqual(Forms.display("Tue 9–5", for: question), "Tue 9–5")
        let allDay = BusyTime(day: "2026-12-31", start: 0, end: 24 * 60)
        XCTAssertTrue(allDay.allDay)
        XCTAssertTrue(Forms.busyLine(allDay).contains("All day · Not free at all"))
    }

    func testBusyTimeCleanedKeepsEndAfterStart() {
        let time = BusyTime(day: "2026-12-31", start: 600, end: 540, note: "  Dentist  ").cleaned()
        XCTAssertEqual(time.start, 600)
        XCTAssertEqual(time.end, 601)
        XCTAssertEqual(time.note, "Dentist")
        XCTAssertEqual(Forms.timeLabel(0), "12:00 AM")
        XCTAssertEqual(Forms.timeLabel(12 * 60 + 5), "12:05 PM")
    }

    func testBusyTimeDecodesMissingFields() throws {
        let list = try JSONDecoder().decode([BusyTime].self, from: Data(#"[{"day":"2026-12-31","level":"later"}]"#.utf8))
        XCTAssertEqual(list.first?.start, 0)
        XCTAssertEqual(list.first?.end, 24 * 60)
        XCTAssertEqual(list.first?.level, .full)
    }
}
