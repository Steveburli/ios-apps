import XCTest
@testable import ThoughtsKit

final class InlineMarkdownTests: XCTestCase {
    func marks(_ text: String) -> [InlineMark] {
        InlineMarkdown.spans(in: text).map(\.mark)
    }

    func content(_ text: String) -> [String] {
        let ns = text as NSString
        return InlineMarkdown.spans(in: text).map { ns.substring(with: NSRange(location: $0.content.lowerBound, length: $0.content.count)) }
    }

    func testFindsEachStyle() {
        let text = "a **bold** b *it* c _also_ d ~~gone~~ e `x = 1` f [site](example.com)"
        XCTAssertEqual(marks(text), [.bold, .italic, .italic, .strike, .code, .link("example.com")])
        XCTAssertEqual(content(text), ["bold", "it", "also", "gone", "x = 1", "site"])
        let bold = InlineMarkdown.spans(in: text)[0]
        XCTAssertEqual(bold.markers, [2..<4, 8..<10])
        XCTAssertEqual(bold.whole, 2..<10)
    }

    func testLeavesOrdinaryTextAlone() {
        XCTAssertTrue(marks("2 * 3 * 4").isEmpty, "Spaced stars are math")
        XCTAssertTrue(marks("snake_case_name").isEmpty, "Underscores inside words")
        XCTAssertTrue(marks("** not bold **").isEmpty)
        XCTAssertTrue(marks("price: $5*").isEmpty)
        XCTAssertEqual(marks("**bold**"), [.bold], "Bold isn't also read as italic")
    }

    func testNothingInsideCode() {
        XCTAssertEqual(marks("`**not bold**`"), [.code])
        XCTAssertEqual(marks("[a *b*](x_y_z)"), [.link("x_y_z"), .italic], "Styles in a label, none in the address")
    }

    func testRangesAreUTF16() {
        let text = "👍 **ok**"
        let span = InlineMarkdown.spans(in: text)[0]
        XCTAssertEqual(span.content, 5..<7)
    }

    func testPlain() {
        XCTAssertEqual(InlineMarkdown.plain("**Hi** _there_ [site](x.com) `code`"), "Hi there site code")
        XCTAssertEqual(InlineMarkdown.plain("no marks"), "no marks")
    }

    func testToggleWrapsSelection() {
        let result = InlineMarkdown.toggle(.bold, in: "make this bold", selection: 5..<9)
        XCTAssertEqual(result.text, "make **this** bold")
        XCTAssertEqual(result.selection, 7..<11)
    }

    func testToggleKeepsSpacesOutside() {
        let result = InlineMarkdown.toggle(.italic, in: "a word here", selection: 1..<7)
        XCTAssertEqual(result.text, "a *word* here")
        XCTAssertEqual(result.selection, 3..<7)
    }

    func testToggleOffInsideOrWhole() {
        let off = InlineMarkdown.toggle(.bold, in: "make **this** bold", selection: 9..<9)
        XCTAssertEqual(off.text, "make this bold")
        XCTAssertEqual(off.selection, 7..<7)
        let whole = InlineMarkdown.toggle(.bold, in: "make **this** bold", selection: 5..<13)
        XCTAssertEqual(whole.text, "make this bold")
        XCTAssertEqual(whole.selection, 5..<9)
        let inner = InlineMarkdown.toggle(.strike, in: "~~old~~", selection: 2..<5)
        XCTAssertEqual(inner.text, "old")
        XCTAssertEqual(inner.selection, 0..<3)
    }

    func testToggleWithNoSelectionInsertsPair() {
        let result = InlineMarkdown.toggle(.code, in: "run ", selection: 4..<4)
        XCTAssertEqual(result.text, "run ``")
        XCTAssertEqual(result.selection, 5..<5)
    }

    func testItalicInsideBoldIsItsOwnStyle() {
        let result = InlineMarkdown.toggle(.italic, in: "**bold**", selection: 2..<6)
        XCTAssertEqual(result.text, "***bold***")
    }

    func testAddLink() {
        let labeled = InlineMarkdown.addLink("example.com", in: "see the docs", selection: 8..<12)
        XCTAssertEqual(labeled.text, "see the [docs](example.com)")
        XCTAssertEqual(labeled.cursor, 27)
        let bare = InlineMarkdown.addLink(" https://a.b/c d ", in: "go ", selection: 3..<3)
        XCTAssertEqual(bare.text, "go [https://a.b/c%20d](https://a.b/c%20d)")
    }

    func testLinkAtCursorAndOpenableURL() {
        let text = "read [this](example.com) now"
        XCTAssertEqual(InlineMarkdown.link(at: 7, in: text), "example.com")
        XCTAssertNil(InlineMarkdown.link(at: 2, in: text))
        XCTAssertEqual(InlineMarkdown.openableURL("example.com")?.absoluteString, "https://example.com")
        XCTAssertEqual(InlineMarkdown.openableURL("http://a.b")?.absoluteString, "http://a.b")
        XCTAssertEqual(InlineMarkdown.openableURL("mailto:me@x.com")?.absoluteString, "mailto:me@x.com")
        XCTAssertNil(InlineMarkdown.openableURL("  "))
    }

    func testSearchSnippetsDropMarks() {
        var w = Workspace()
        let id = w.createPage(title: "Notes", blocks: [Block(text: "The **launch** moved")])
        XCTAssertEqual(w.search("moved").first?.pageID, id)
        XCTAssertEqual(w.search("moved").first?.snippet, "The launch moved")
    }
}
