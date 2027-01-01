import XCTest
@testable import ArgumentKit

final class EngineTests: XCTestCase {
    func claim(_ id: String, parent: String? = nil, importance: Int = 3, confidence: Int = 60, familiarity: Int = 3,
               cloud: Bool = false, sources: [Source] = [], disputedBy: [String] = []) -> Claim {
        Claim(id: id, parent: parent, text: id, importance: importance, confidence: confidence, familiarity: familiarity,
              cloud: cloud, sources: sources, disputedBy: disputedBy)
    }

    func src(_ id: String, _ kind: SourceKind = .study, title: String? = nil, lean: Lean = .neutral) -> Source {
        Source(id: id, title: title ?? id, kind: kind, lean: lean)
    }

    func testMoreIndependentSourcesAreStrongerUpToThree() {
        let map = ArgumentMap(trust: ["study": .trust], claims: [
            claim("one", sources: [src("a")]),
            claim("two", sources: [src("a"), src("b")]),
            claim("three", sources: [src("a"), src("b"), src("c")]),
            claim("four", sources: [src("a"), src("b"), src("c"), src("d")]),
        ])
        let r = Engine.evaluate(map).claims
        XCTAssertEqual(r["one"]?.tier, "I")
        XCTAssertEqual(r["two"]?.tier, "II")
        XCTAssertEqual(r["three"]?.tier, "IXI")
        XCTAssertLessThan(r["one"]!.strength, r["two"]!.strength)
        XCTAssertLessThan(r["two"]!.strength, r["three"]!.strength)
        XCTAssertEqual(r["three"]!.strength, r["four"]!.strength, accuracy: 1e-9)
    }

    func testSameTitleCountsOnce() {
        let map = ArgumentMap(claims: [claim("c", sources: [src("a", title: "Report"), src("b", title: " report ")])])
        XCTAssertEqual(Engine.evaluate(map).claims["c"]?.tier, "I")
    }

    func testTermitesHollowOutConfidentClaimsYouHaventResearched() {
        let solid = ArgumentMap(claims: [claim("c", confidence: 90, familiarity: 4, sources: [src("a")])])
        let hollow = ArgumentMap(claims: [claim("c", confidence: 90, familiarity: 1, sources: [src("a")])])
        let a = Engine.evaluate(solid).claims["c"]!, b = Engine.evaluate(hollow).claims["c"]!
        XCTAssertTrue(b.termites)
        XCTAssertEqual(b.strength, a.strength * K.termiteFactor, accuracy: 1e-9)
    }

    func testWindBlowsAwayBeliefClouds() {
        let map = ArgumentMap(trust: ["study": .trust], claims: [
            claim("c", importance: 5, cloud: true),
            claim("d", sources: [src("a"), src("b")]),
        ])
        let w = Engine.wind(map)
        XCTAssertEqual(w.fallen, ["c"])
        XCTAssertLessThan(w.after, w.before)
    }

    func testOpponentDropsDistrustedSourcesAndRejectedPremises() {
        let map = ArgumentMap(trust: ["news": .trust, "study": .trust], claims: [
            claim("c", sources: [src("a", .news, lean: .left), src("b", .news, lean: .right)]),
            claim("d", sources: [src("e")], disputedBy: ["conservative"]),
        ])
        let o = Engine.combat(map, Perspective.find("conservative")!)
        XCTAssertEqual(o.sourcesOut, [Engine.SourceRemoval(claim: "c", source: "a")])
        XCTAssertEqual(o.rejected, ["d"])
        XCTAssertTrue(o.fallen.contains("d"))
        XCTAssertTrue(Engine.lines(map, o).contains { $0.text.contains("left-leaning") })
    }

    func testEmptyMapIsAnEmptyLot() {
        let e = Engine.evaluate(ArgumentMap())
        XCTAssertEqual(e.grade.id, "empty")
        XCTAssertFalse(e.toppled)
    }

    func testOutlineLabels() {
        let map = ArgumentMap(claims: [claim("a"), claim("b"), claim("b1", parent: "b"), claim("b2", parent: "b")])
        XCTAssertEqual(map.outline.map(\.label), ["1", "2", "2a", "2b"])
        var copy = map
        copy.removeClaim("b")
        XCTAssertEqual(copy.claims.map(\.id), ["a"])
    }

    /// A map as a friend gets it: source and counter ids and the owner's own bookkeeping aren't sent.
    private func asSent(_ map: ArgumentMap) -> ArgumentMap {
        var map = map
        map.counted = []
        map.created = ""
        map.updated = ""
        map.trust = map.trust.filter { $0.value != .unfamiliar }
        for i in map.claims.indices {
            for j in map.claims[i].sources.indices { map.claims[i].sources[j].id = "" }
            for j in map.claims[i].counters.indices { map.claims[i].counters[j].id = "" }
        }
        return map
    }

    func testShareCodesRoundTrip() throws {
        var map = Catalog.example
        map.thesis = "Café ☕ means “coffee”"
        let back = try ShareCode.decode("Open this: " + ShareCode.link(map))
        XCTAssertEqual(asSent(back), asSent(map))
        XCTAssertEqual(Engine.evaluate(back).score, Engine.evaluate(map).score)
        XCTAssertThrowsError(try ShareCode.decode("hello"))
        XCTAssertThrowsError(try ShareCode.decode("MMA2.!!!"))
        let code = ShareCode.encode(map)
        XCTAssertLessThan(code.count, 1500)
        XCTAssertThrowsError(try ShareCode.decode(String(code.prefix(code.count / 2))))
    }

    func testEveryFieldSurvivesAShareCode() throws {
        let map = ArgumentMap(
            id: "m", topic: "t", thesis: "th", stance: .against, author: "A", basedOn: "b", trust: ["study": .trust, "news": .distrust],
            claims: [
                Claim(id: "c1", text: "one", importance: 5, confidence: 0, familiarity: 1, cloud: true, votes: 4,
                      sources: [Source(title: "s", url: "https://example.com/a", kind: .study, lean: .left)],
                      counters: [Counter(text: "x", strength: 1, answered: true)], disputedBy: ["skeptic"], link: "other"),
                Claim(id: "c2", parent: "c1", text: "two", confidence: 50),
            ])
        XCTAssertEqual(asSent(try ShareCode.decode(ShareCode.encode(map))), asSent(map))
    }

    func testCodesFromTheFirstVersionStillOpen() throws {
        let json = try JSONEncoder().encode(Catalog.example)
        let old = "MMA1." + json.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        XCTAssertEqual(try ShareCode.decode(old), Catalog.example)
    }

    func testDecodingRepairsBadInput() throws {
        let json = #"{"stance":"maybe","claims":[{"importance":99,"confidence":-5,"sources":[{"kind":"tabloid","lean":"up"}],"disputedBy":["martian","skeptic"]}]}"#
        let map = try JSONDecoder().decode(ArgumentMap.self, from: Data(json.utf8))
        XCTAssertEqual(map.stance, .unsure)
        XCTAssertEqual(map.claims[0].importance, 5)
        XCTAssertEqual(map.claims[0].confidence, 0)
        XCTAssertEqual(map.claims[0].sources[0].kind, .news)
        XCTAssertEqual(map.claims[0].sources[0].lean, .neutral)
        XCTAssertEqual(map.claims[0].disputedBy, ["skeptic"])
    }

    func testObjectionsLineUpWithTheirClaims() throws {
        let mine = ArgumentMap(id: "m", claims: [
            Claim(id: "a", text: "A", counters: [Counter(text: "Already there")]), Claim(id: "b", text: "B"), Claim(id: "c", text: "C"),
        ])
        var rating = try ShareCode.decode(ShareCode.encode(ArgumentMap(id: "r", basedOn: "m", claims: [
            Claim(id: "b", text: "B", counters: [Counter(text: " One story isn't a trend. ")]),
            Claim(id: "a", text: "A", counters: [Counter(text: "already there")]),
            Claim(id: "c", text: "C", counters: [Counter(text: "  ")]),
            Claim(id: "own", text: "Mine", counters: [Counter(text: "Not about your map")]),
        ])))
        XCTAssertEqual(Objection.list(owner: mine, rating: rating), [
            Objection(claim: "a", text: "already there", known: true),
            Objection(claim: "b", text: "One story isn't a trend.", known: false),
        ])
        rating.basedOn = ""
        XCTAssertEqual(Objection.list(owner: mine, rating: rating), [])
        XCTAssertEqual(Objection.list(owner: Catalog.example, rating: Catalog.exampleFriend).count, 1)
    }

    func testFallacyStartsSwapsAndComesOff() {
        let one = Catalog.fallacies[0], two = Catalog.fallacies[1]
        var text = one.toggled(in: "my point")
        XCTAssertEqual(text, "\(one.label): \(one.text) my point")
        XCTAssertEqual(Fallacy.starting(text), one)
        text = two.toggled(in: text)
        XCTAssertEqual(text, "\(two.label): \(two.text) my point")
        XCTAssertEqual(two.toggled(in: text), "my point")
    }

    func testCatalogLoads() {
        XCTAssertEqual(Catalog.example.claims.count, 5)
        XCTAssertEqual(Catalog.exampleFriend.claims.count, 6)
        XCTAssertFalse(Catalog.topics.isEmpty)
    }
}
