import XCTest
@testable import FWKKit

final class VotesTests: XCTestCase {
    private func ballot(_ first: [Vote], _ second: [Vote?]) -> Ballot {
        var ballot = Ballot(cards: first.indices.map { "c\($0)" })
        for (i, vote) in first.enumerated() { ballot.first["c\(i)"] = vote }
        for (i, vote) in second.enumerated() { ballot.second["c\(i)"] = vote }
        return ballot
    }

    func testSavedValuesMatchMutual() {
        XCTAssertEqual(Vote.allCases.map(\.rawValue), ["super", "like", "nope", "veto"])
        XCTAssertEqual(Vote.allCases.map(\.label), ["Love", "Like", "Nope", "Never"])
    }

    func testShortlistIsLovesAndLikes() {
        let b = ballot([.love, .like, .nope, .never], [])
        XCTAssertEqual(b.shortlist, ["c0", "c1"])
        XCTAssertEqual(b.secondQueue, ["c0", "c1"])
    }

    func testBothLovedWins() {
        let out = Results.both(ballot([.love, .love, .like], [.love, .like, .like]))
        XCTAssertEqual(out.map(\.title), ["Both loved"])
        XCTAssertEqual(out[0].ids, ["c0"])
    }

    func testFallsBackToLovedAndLikedThenBothLiked() {
        let out = Results.both(ballot([.like, .love, .like], [.like, .like, .nope]))
        XCTAssertEqual(out.map(\.title), ["One loved, one liked", "Both liked"])
        XCTAssertEqual(out.map(\.ids), [["c1"], ["c0"]])
    }

    func testAllNopeMatchesNothing() {
        XCTAssertEqual(Results.both(ballot([.love, .like], [.nope, .nope])), [])
    }

    func testSolo() {
        let out = Results.solo(ballot([.like, .love, .nope], []))
        XCTAssertEqual(out.map(\.ids), [["c1"], ["c0"]])
    }
}
