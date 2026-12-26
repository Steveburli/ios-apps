import XCTest
@testable import PauseAndAskKit

final class AskTests: XCTestCase {
    private func link(_ url: String, _ type: String) -> TranscriptLink {
        TranscriptLink(url: URL(string: url)!, type: type)
    }

    func testPicksTimedTranscripts() {
        let links = [link("https://e.com/a.html", "text/html"), link("https://e.com/a.srt", "application/srt"),
                     link("https://e.com/a", "text/vtt"), link("https://e.com/a.json", ""), link("https://e.com/a.txt", "text/plain")]
        XCTAssertEqual(TranscriptFormats.usable(links).map(\.url.absoluteString),
                       ["https://e.com/a.json", "https://e.com/a", "https://e.com/a.srt"])
    }

    func testWebVTT() throws {
        let text = """
            WEBVTT

            NOTE made by hand

            1
            00:01.000 --> 00:04.000 align:start
            <v Dana Reyes>So why did
            porches &amp; stoops vanish?</v>

            01:00:05.500 --> 01:00:09.000
            <v Omar Lind>Air conditioning.
            """
        let found = try XCTUnwrap(TranscriptFormats.parse(Data(text.utf8)))
        XCTAssertEqual(found, [
            TranscriptSegment(start: 1, end: 4, text: "So why did porches & stoops vanish?", speaker: "Dana Reyes"),
            TranscriptSegment(start: 3605.5, end: 3609, text: "Air conditioning.", speaker: "Omar Lind"),
        ])
    }

    func testSRTWithWindowsLines() throws {
        let text = "\u{FEFF}1\r\n00:00:01,000 --> 00:00:02,000\r\nHello there.\r\n\r\n2\r\n00:00:40,000 --> 00:00:41,000\r\nBye.\r\n"
        let found = try XCTUnwrap(TranscriptFormats.parse(Data(text.utf8)))
        XCTAssertEqual(found.map(\.text), ["Hello there.", "Bye."])
        XCTAssertEqual(found.map(\.start), [1, 40])
    }

    func testJSONJoinsWords() throws {
        let text = """
            {"version":"1.0.0","segments":[
              {"speaker":"Dana","startTime":0.5,"endTime":0.9,"body":"Hello"},
              {"speaker":"Dana","startTime":0.9,"endTime":1.4,"body":"everyone."},
              {"startTime":"broken"},
              {"speaker":"Omar","startTime":2,"endTime":3,"body":"Hi."},
              {"speaker":"Omar","startTime":30,"endTime":31,"body":"Later."}]}
            """
        let found = try XCTUnwrap(TranscriptFormats.parse(Data(text.utf8)))
        XCTAssertEqual(found.map(\.text), ["Hello everyone.", "Hi.", "Later."])
        XCTAssertEqual(found[0].end, 1.4)
    }

    func testNoTimesMeansNoTranscript() {
        XCTAssertNil(TranscriptFormats.parse(Data("<html><p>Hello</p></html>".utf8)))
        XCTAssertNil(TranscriptFormats.parse(Data("Just words".utf8)))
        XCTAssertNil(TranscriptFormats.parse(Data("{\"segments\":[]}".utf8)))
        XCTAssertNil(TranscriptFormats.parse(Data()))
    }

    // MARK: - What still needs turning into text

    func testPiecesAreNewestFirst() {
        let pieces = AskWindow.pieces(for: Transcript(), at: 1000)
        XCTAssertEqual(pieces, [TimeSpan(start: 700, end: 1000), TimeSpan(start: 400, end: 700)])
        XCTAssertEqual(AskWindow.pieces(for: Transcript(), at: 340), [TimeSpan(start: 0, end: 340)])
        XCTAssertEqual(AskWindow.pieces(for: Transcript(complete: []), at: 1000), [])
        XCTAssertEqual(AskWindow.pieces(for: Transcript(), at: 0), [])
    }

    func testOnlyGapsAreDone() {
        var transcript = Transcript()
        transcript.add([TranscriptSegment(start: 450, end: 460, text: "b")], covering: TimeSpan(start: 400, end: 700))
        transcript.add([TranscriptSegment(start: 100, end: 110, text: "a")], covering: TimeSpan(start: 0, end: 200))
        XCTAssertEqual(transcript.segments.map(\.text), ["a", "b"])
        XCTAssertEqual(transcript.gaps(in: TimeSpan(start: 150, end: 750)),
                       [TimeSpan(start: 200, end: 400), TimeSpan(start: 700, end: 750)])
        // A second or so isn't worth another pass.
        XCTAssertEqual(transcript.gaps(in: TimeSpan(start: 500, end: 701)), [])

        transcript.add([], covering: TimeSpan(start: 200, end: 400))
        XCTAssertEqual(transcript.covered, [TimeSpan(start: 0, end: 700)])
        XCTAssertEqual(AskWindow.pieces(for: transcript, at: 700), [])
    }

    func testTranscriptSavesAndLoads() throws {
        var transcript = Transcript()
        transcript.add([TranscriptSegment(start: 1, end: 2, text: "a", speaker: "D")], covering: TimeSpan(start: 0, end: 5))
        let data = try JSONEncoder().encode(transcript)
        XCTAssertEqual(try JSONDecoder().decode(Transcript.self, from: data), transcript)
    }

    func testTextKeepsTheNewestWords() {
        let transcript = Transcript(complete: [
            TranscriptSegment(start: 0, end: 10, text: "Too old."),
            TranscriptSegment(start: 100, end: 110, text: "First words.", speaker: "Dana"),
            TranscriptSegment(start: 110, end: 120, text: "More words.", speaker: "Dana"),
            TranscriptSegment(start: 120, end: 130, text: "Last words.", speaker: "Omar"),
            TranscriptSegment(start: 200, end: 210, text: "Not heard yet."),
        ])
        let span = TimeSpan(start: 50, end: 150)
        XCTAssertEqual(transcript.text(in: span, limit: 500), "Dana: First words. More words.\nOmar: Last words.")
        XCTAssertEqual(transcript.text(in: span, limit: 35), "Dana: More words.\nOmar: Last words.")
        XCTAssertEqual(transcript.text(in: TimeSpan(start: 300, end: 400), limit: 500), "")

        let long = Transcript(complete: [TranscriptSegment(start: 0, end: 5, text: String(repeating: "x", count: 900) + "end")])
        let cut = long.text(in: TimeSpan(start: 0, end: 5), limit: 100)
        XCTAssertLessThanOrEqual(cut.count, 100)
        XCTAssertTrue(cut.hasSuffix("end"))
    }

    // MARK: - The prompt

    func testPromptFitsAndHoldsTheParts() {
        var episode = Episode(id: "e", showID: "s", showTitle: "Porch & Parcel", showAuthor: "Reyes and Lind",
                              title: "Why porches came back", audioURL: URL(string: "https://example.com/e.mp3")!)
        episode.people = ["Dana Reyes", "Omar Lind"]
        episode.summary = String(repeating: "A long summary. ", count: 400)
        let words = (0..<600).map { TranscriptSegment(start: Double($0), end: Double($0) + 1, text: "Some words said here at \($0).") }
        let span = AskWindow.span(at: 600)
        let prompts = AskPrompt.transcriptLimits.map {
            AskPrompt.prompt(question: "  Would you\n\n\nbuild one? ", episode: episode,
                             transcript: Transcript(complete: words), span: span, transcriptLimit: $0)
        }
        XCTAssertTrue(prompts[0].contains("PEOPLE: Dana Reyes, Omar Lind"))
        XCTAssertTrue(prompts[0].contains("THE LISTENER ASKS: Would you\n\nbuild one?"))
        XCTAssertTrue(prompts[0].contains("said here at 599."))
        // 3.7 characters a token, leaving room for the answer in the 4,096-token window.
        let tokens = Double(prompts[0].count + AskPrompt.instructions.count) / 3.7 + Double(AskPrompt.answerTokens)
        XCTAssertLessThan(tokens, 4096)
        XCTAssertGreaterThan(prompts[0].count, prompts[1].count)
        XCTAssertGreaterThan(prompts[1].count, prompts[2].count)
        XCTAssertEqual(AskPrompt.cleaned(String(repeating: "a", count: 900)).count, AskPrompt.questionLimit)
    }

    func testTidyAnswer() {
        XCTAssertEqual(AskPrompt.tidyAnswer(" \"We'd build one.\" "), "We'd build one.")
        XCTAssertEqual(AskPrompt.tidyAnswer("Answer: Sure."), "Sure.")
        XCTAssertEqual(AskPrompt.tidyAnswer("\"Yes\" and \"no\""), "\"Yes\" and \"no\"")
        XCTAssertEqual(AskPrompt.tidyAnswer("“Sure thing.”"), "Sure thing.")
        XCTAssertEqual(AskPrompt.tidyAnswer(""), "")
    }

    func testSpeechLanguages() {
        XCTAssertEqual(AskPrompt.speechLanguages(feed: "en-us", phone: "en-US"), ["en-us"])
        XCTAssertEqual(AskPrompt.speechLanguages(feed: "en", phone: "en-GB"), ["en-GB", "en-US", "en"])
        XCTAssertEqual(AskPrompt.speechLanguages(feed: nil, phone: "en-US"), ["en-US"])
        XCTAssertEqual(AskPrompt.speechLanguages(feed: "es", phone: "en-US"), ["es"])
        XCTAssertEqual(AskPrompt.speechLanguages(feed: "es_MX", phone: "en-US"), ["es-MX"])
    }
}
