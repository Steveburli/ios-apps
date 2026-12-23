import XCTest
@testable import MutualKit

final class DeckFileTests: XCTestCase {
    private func card(_ id: String, _ draft: CardDraft) -> Card {
        Card(id: id, groupID: "g", deckID: "d", draft: draft, order: 1,
             createdAt: Date(timeIntervalSince1970: 1_790_000_000))
    }

    /// Fishers Guide's PlaceDeckTests.testReadsAFileSharedByMutual reads this
    /// same shape: keep the two together.
    func testWritesTheSharedFormat() throws {
        let file = DeckFile(title: "Weekend ideas", cards: [
            card("a1", CardDraft(title: "Holland Park", details: "Try the splash pad\nAddress: 1 Park Rd",
                                 link: "https://maps.apple.com/?q=Holland%20Park&ll=39.9581,-86.0156")),
            card("a2", CardDraft(title: "Mystery Spot", subtitle: "Fishers · free")),
        ])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: file.data()) as? [String: Any])
        XCTAssertEqual(object["format"] as? String, "mutual-deck")
        XCTAssertEqual(object["version"] as? Int, 1)
        XCTAssertEqual(object["title"] as? String, "Weekend ideas")
        let places = try XCTUnwrap(object["places"] as? [[String: Any]])
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[0]["id"] as? String, "a1")
        XCTAssertEqual(places[0]["name"] as? String, "Holland Park")
        XCTAssertEqual(places[0]["note"] as? String, "Try the splash pad")
        XCTAssertEqual(places[0]["address"] as? String, "1 Park Rd")
        XCTAssertEqual(places[0]["lat"] as? Double, 39.9581)
        XCTAssertEqual(places[0]["lon"] as? Double, -86.0156)
        XCTAssertEqual(places[1]["note"] as? String, "Fishers · free")
        XCTAssertNil(places[1]["lat"])
        XCTAssertEqual(file.places[1].searchText, "Mystery Spot")
    }

    func testPlanCardUsesItsFirstLocatedStop() {
        let plan = Itinerary(stops: [
            .init(place: "Unknown"),
            .init(place: "Siam Square", address: "936 Virginia Ave", latitude: 39.75, longitude: -86.14),
        ])
        let place = DeckFile(title: "Night", cards: [card("p", CardDraft(title: "Fountain Square night", plan: plan))]).places[0]
        XCTAssertEqual(place.lat, 39.75)
        XCTAssertEqual(place.address, "936 Virginia Ave")
    }

    func testFileNameAndLongNotes() {
        XCTAssertEqual(DeckFile(title: "Eat/drink?", cards: []).fileName, "Eat drink.json")
        XCTAssertEqual(DeckFile(title: " / ", cards: []).fileName, "Mutual deck.json")
        let long = card("l", CardDraft(title: "Long", details: String(repeating: "a", count: 400)))
        XCTAssertEqual(DeckFile(title: "t", cards: [long]).places[0].note.count, 200)
    }
}
