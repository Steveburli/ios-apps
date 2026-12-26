import XCTest
@testable import PauseAndAskKit

final class FeedTests: XCTestCase {
    private let known = Show(feedURL: URL(string: "https://example.com/feed.xml")!, title: "Search title",
                             author: "Search author", artworkURL: URL(string: "https://example.com/search.jpg"))

    private let feed = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"
          xmlns:podcast="https://podcastindex.org/namespace/1.0" xmlns:content="http://purl.org/rss/1.0/modules/content/">
        <channel>
          <title>Porch &amp; Parcel</title>
          <language>en-us</language>
          <image><url>https://example.com/old.jpg</url><title>Not the title</title></image>
          <itunes:image href="https://example.com/show.jpg"/>
          <description><![CDATA[<p>Two friends.</p><p>One porch.</p>]]></description>
          <item>
            <title>Why porches came back</title>
            <guid isPermaLink="false">ep-2</guid>
            <pubDate>Tue, 03 Nov 2026 09:00:00 -0500</pubDate>
            <itunes:duration>1:02:03</itunes:duration>
            <enclosure url="https://cdn.example.com/2.mp3?a=1&amp;b=2" length="100" type="audio/mpeg"/>
            <description><![CDATA[Line one<br/>Line &quot;two&quot; &#8212; done]]></description>
            <podcast:transcript url="https://example.com/2.html" type="text/html"/>
            <podcast:transcript url="https://example.com/2.srt" type="application/x-subrip"/>
            <podcast:transcript url="https://example.com/2.vtt" type="text/vtt"/>
            <podcast:person role="host">Dana Reyes</podcast:person>
            <podcast:person role="guest">Omar Lind</podcast:person>
          </item>
          <item>
            <title>A video extra</title><guid>ep-v</guid>
            <enclosure url="https://cdn.example.com/v.mp4" type="video/mp4"/>
          </item>
          <item>
            <title>Bonus with no ID</title>
            <pubDate>Mon, 1 Nov 2026 09:00:00 GMT</pubDate>
            <itunes:duration>754</itunes:duration>
            <itunes:image href="https://example.com/bonus.jpg"/>
            <enclosure url="https://cdn.example.com/play/1" type="audio/x-m4a"/>
          </item>
          <item>
            <title>Same ID again</title><guid>ep-2</guid>
            <enclosure url="https://cdn.example.com/2b.mp3" type="audio/mpeg"/>
          </item>
          <item><title>Only text</title><guid>ep-t</guid></item>
          <itunes:author>Reyes and Lind</itunes:author>
        </channel></rss>
        """

    func testReadsShowAndEpisodes() throws {
        let result = try FeedParser.parse(Data(feed.utf8), known: known)
        XCTAssertEqual(result.show.id, known.id)
        XCTAssertEqual(result.show.title, "Porch & Parcel")
        XCTAssertEqual(result.show.author, "Reyes and Lind")
        XCTAssertEqual(result.show.summary, "Two friends.\n\nOne porch.")
        XCTAssertEqual(result.show.artworkURL?.absoluteString, "https://example.com/show.jpg")
        XCTAssertEqual(result.episodes.map(\.title), ["Why porches came back", "Bonus with no ID"])

        let first = result.episodes[0]
        XCTAssertEqual(first.id, "https://example.com/feed.xml|ep-2")
        XCTAssertEqual(first.duration, 3723)
        XCTAssertEqual(first.audioURL.absoluteString, "https://cdn.example.com/2.mp3?a=1&b=2")
        XCTAssertEqual(first.summary, "Line one\nLine \"two\" — done")
        XCTAssertEqual(first.people, ["Dana Reyes", "Omar Lind"])
        XCTAssertEqual(first.published, Date(timeIntervalSince1970: 1_793_714_400))
        XCTAssertEqual(first.language, "en-us")
        // The author came after the episodes in the file, and still reaches them.
        XCTAssertEqual(first.showAuthor, "Reyes and Lind")
        XCTAssertEqual(first.artworkURL?.absoluteString, "https://example.com/show.jpg")
        XCTAssertEqual(first.transcripts.count, 3)
        XCTAssertTrue(first.fileName.hasSuffix(".mp3"))
    }

    func testOddEpisodeStillWorks() throws {
        let bonus = try FeedParser.parse(Data(feed.utf8), known: known).episodes[1]
        // The date's weekday is wrong (it was a Sunday), which mustn't lose the date.
        XCTAssertEqual(bonus.published, Date(timeIntervalSince1970: 1_793_523_600))
        XCTAssertEqual(bonus.id, "https://example.com/feed.xml|https://cdn.example.com/play/1")
        XCTAssertEqual(bonus.duration, 754)
        XCTAssertEqual(bonus.artworkURL?.absoluteString, "https://example.com/bonus.jpg")
        XCTAssertTrue(bonus.fileName.hasSuffix(".m4a"))
    }

    func testCutOffFeedKeepsWhatCameFirst() throws {
        let cut = String(feed.prefix(upTo: feed.range(of: "A video extra")!.lowerBound))
        XCTAssertEqual(try FeedParser.parse(Data(cut.utf8), known: known).episodes.count, 1)
    }

    func testNotAFeed() {
        XCTAssertThrowsError(try FeedParser.parse(Data("<html><body>Hi</body></html>".utf8), known: known))
        XCTAssertThrowsError(try FeedParser.parse(Data(), known: known))
    }

    func testSearch() throws {
        let url = try XCTUnwrap(Directory.searchURL("  rock + roll & more ", country: "us"))
        XCTAssertTrue(url.absoluteString.contains("term=rock%20%2B%20roll%20%26%20more"), url.absoluteString)
        XCTAssertTrue(url.absoluteString.contains("country=US"))
        XCTAssertNil(Directory.searchURL("   "))

        let answer = """
            {"resultCount":3,"results":[
              {"collectionName":"One","artistName":"A","feedUrl":"https://example.com/1","artworkUrl600":"https://example.com/1.jpg"},
              {"collectionName":"No feed","artistName":"B"},
              {"collectionName":"One again","feedUrl":"https://example.com/1"},
              {"collectionName":7,"feedUrl":"https://example.com/bad"},
              {"feedUrl":"https://example.com/2","artworkUrl100":"https://example.com/2.jpg"}]}
            """
        let shows = try Directory.shows(from: Data(answer.utf8))
        XCTAssertEqual(shows.map(\.title), ["One", "Podcast"])
        XCTAssertEqual(shows[1].artworkURL?.absoluteString, "https://example.com/2.jpg")
    }

    func testClock() {
        XCTAssertEqual(Times.string(0), "0:00")
        XCTAssertEqual(Times.string(247.9), "4:07")
        XCTAssertEqual(Times.string(3723), "1:02:03")
        XCTAssertEqual(Times.string(.nan), "0:00")
        XCTAssertEqual(Times.length(20), "1 min")
        XCTAssertEqual(Times.length(4320), "1 hr 12 min")
        XCTAssertEqual(Times.length(3600), "1 hr")
        XCTAssertEqual(Times.seconds("62:03"), 3723)
        XCTAssertEqual(Times.seconds("00:00:12,500"), 12.5)
        XCTAssertNil(Times.seconds("soon"))
        XCTAssertNil(Times.seconds(""))
        XCTAssertNil(Times.seconds("1::2"))
    }

    func testPlainText() {
        XCTAssertEqual(PlainText.fromHTML("3 < 4 & 5 > 2 &amp; &#x27;ok&#39; &nope; <b>bold</b>"), "3 < 4 & 5 > 2 & 'ok' &nope; bold")
        XCTAssertEqual(PlainText.fromHTML("<p>a</p>\r\n\r\n<p>b&nbsp; c</p>"), "a\n\nb c")
        XCTAssertEqual(PlainText.shortened("one two three", to: 9), "one two…")
        XCTAssertEqual(PlainText.shortened("short", to: 9), "short")
    }

    func testStableIDNeverChanges() {
        // Downloads are filed under this, so it has to come out the same in every version.
        XCTAssertEqual(StableID.fileSafe(""), "cbf29ce484222325")
        XCTAssertEqual(StableID.fileSafe("a"), "af63dc4c8601ec8c")
    }
}
