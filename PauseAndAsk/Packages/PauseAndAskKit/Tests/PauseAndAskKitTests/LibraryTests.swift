import XCTest
@testable import PauseAndAskKit

final class LibraryTests: XCTestCase {
    private func episode(_ id: String) -> Episode {
        Episode(id: id, showID: "s", showTitle: "Show", title: "Episode \(id)", audioURL: URL(string: "https://example.com/\(id).mp3")!)
    }

    private func day(_ n: Double) -> Date { Date(timeIntervalSince1970: n * 86_400) }

    func testRecentShows() {
        var library = Library()
        for n in 0..<35 { library.opened(Show(feedURL: URL(string: "https://example.com/\(n)")!, title: "\(n)")) }
        library.opened(Show(feedURL: URL(string: "https://example.com/20")!, title: "20 renamed"))
        XCTAssertEqual(library.shows.count, Library.recentShowLimit)
        XCTAssertEqual(library.shows[0].title, "20 renamed")
        XCTAssertEqual(library.shows.filter { $0.id.hasSuffix("/20") }.count, 1)
    }

    func testPositionAndFinishing() {
        var library = Library()
        library.played(episode("a"), at: day(1))
        library.setPosition(100, length: 1000, for: "a")
        XCTAssertEqual(library.saved("a")?.position, 100)
        XCTAssertEqual(library.saved("a")?.progress ?? 0, 0.1, accuracy: 0.001)

        // Playing it again keeps the place.
        library.played(episode("a"), at: day(2))
        XCTAssertEqual(library.saved("a")?.position, 100)

        library.setPosition(985, length: 1000, for: "a")
        XCTAssertEqual(library.saved("a")?.finished, true)
        XCTAssertEqual(library.saved("a")?.position, 0)

        library.setPosition(50, length: nil, for: "a")
        XCTAssertEqual(library.saved("a")?.finished, false)
        library.setPosition(.nan, length: nil, for: "a")
        XCTAssertEqual(library.saved("a")?.position, 50)
        library.setPosition(5, length: nil, for: "unknown")
        XCTAssertNil(library.saved("unknown"))
    }

    func testVeryShortEpisodeIsNotFinishedAtOnce() {
        var library = Library()
        library.played(episode("a"), at: day(1))
        library.setPosition(12, length: 30, for: "a")
        XCTAssertEqual(library.saved("a")?.finished, false)
    }

    func testMomentsKeepTheirEpisode() {
        var library = Library()
        library.played(episode("a"), at: day(1))
        library.played(episode("b"), at: day(2))
        XCTAssertEqual(library.recentEpisodes.map(\.episode.id), ["b", "a"])

        let moment = Moment(episodeID: "a", kind: .interesting, time: 60, created: day(3))
        library.add(moment)
        library.removeFromRecent("a")
        library.removeFromRecent("b")
        XCTAssertTrue(library.recentEpisodes.isEmpty)
        XCTAssertNotNil(library.saved("a"), "a moment still points at it")
        XCTAssertNil(library.saved("b"))

        library.removeMoment(moment.id)
        XCTAssertNil(library.saved("a"))
    }

    func testGroups() {
        var library = Library()
        library.played(episode("a"), at: day(1))
        library.played(episode("b"), at: day(1))
        library.add(Moment(episodeID: "a", kind: .note, time: 90, created: day(1), text: "later"))
        library.add(Moment(episodeID: "a", kind: .interesting, time: 30, created: day(2)))
        library.add(Moment(episodeID: "b", kind: .question, time: 10, created: day(5), text: "Why?"))
        library.add(Moment(episodeID: "gone", kind: .note, time: 1, created: day(9)))

        XCTAssertEqual(library.momentGroups().map(\.episode.id), ["b", "a"])
        XCTAssertEqual(library.momentGroups()[1].moments.map(\.time), [30, 90])
        XCTAssertEqual(library.momentGroups(kind: .note).map(\.episode.id), ["a"])
        XCTAssertEqual(library.moments(in: "a").count, 2)
    }

    func testReplayStartsALittleEarlier() {
        XCTAssertEqual(Moment(episodeID: "a", kind: .interesting, time: 100).replayTime, 90)
        XCTAssertEqual(Moment(episodeID: "a", kind: .interesting, time: 4).replayTime, 0)
    }

    // MARK: - Saving

    private func temporaryStore() -> LibraryStore {
        LibraryStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    func testSaveAndLoad() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        XCTAssertEqual(try store.load().library, Library())

        var library = Library()
        library.opened(Show(feedURL: URL(string: "https://example.com/f")!, title: "Show", language: "en"))
        library.played(episode("a"), at: day(1))
        library.add(Moment(episodeID: "a", kind: .question, time: 5, created: day(1), text: "Q", answer: "A"))
        try store.save(library)
        XCTAssertEqual(try store.load().library, library)
    }

    func testDamagedFileIsSetAside() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        try Data("{oops".utf8).write(to: store.fileURL)
        let loaded = try store.load()
        XCTAssertEqual(loaded.library, Library())
        let aside = try XCTUnwrap(loaded.setAside)
        XCTAssertEqual(try String(contentsOf: aside, encoding: .utf8), "{oops")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    func testOldAndOddFilesLoad() throws {
        let json = """
            {"moments":[
               {"episodeID":"a","kind":"interesting","time":12},
               {"kind":"note"},
               {"episodeID":"a","kind":"something new","time":13,"text":"kept"}],
             "episodes":[
               {"episode":{"id":"a","audioURL":"https://example.com/a.mp3"}},
               {"episode":{"id":"no audio"}}],
             "future":true}
            """
        let library = try JSONDecoder().decode(Library.self, from: Data(json.utf8))
        XCTAssertEqual(library.moments.count, 2)
        XCTAssertEqual(library.moments[1].kind, .note)
        XCTAssertEqual(library.moments[1].text, "kept")
        XCTAssertEqual(library.episodes.map(\.episode.id), ["a"])
        XCTAssertTrue(library.shows.isEmpty)
    }
}
