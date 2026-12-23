import XCTest
@testable import GuideKit

final class PlaceDeckTests: XCTestCase {
    func testReadsTheStandardFormat() throws {
        let json = """
        {"format":"mutual-deck","version":1,"title":"Weekend ideas","places":[
          {"id":"holland","name":"Holland Park","note":"Try the splash pad","lat":39.9581,"lon":-86.0156,"address":"11830 Lantern Rd"},
          {"name":"Mystery Spot","note":"No coordinates yet","address":"1 Main St, Fishers, IN"}
        ]}
        """
        let deck = try PlaceDeck.read(Data(json.utf8))
        XCTAssertEqual(deck.title, "Weekend ideas")
        XCTAssertEqual(deck.places.count, 2)
        XCTAssertEqual(deck.places[0].id, "holland")
        XCTAssertEqual(deck.places[0].location, GeoPoint(lat: 39.9581, lon: -86.0156))
        XCTAssertEqual(deck.places[0].address, "11830 Lantern Rd")
        XCTAssertNil(deck.places[1].location, "a place without coordinates is kept so the app can look it up")
    }

    /// What Mutual's Share deck writes (MutualKit's DeckFileTests).
    func testReadsAFileSharedByMutual() throws {
        let json = """
        {
          "format" : "mutual-deck",
          "places" : [
            { "address" : "1 Park Rd", "id" : "a1", "lat" : 39.9581, "lon" : -86.0156, "name" : "Holland Park", "note" : "Try the splash pad" },
            { "id" : "a2", "name" : "Mystery Spot", "note" : "Fishers · free" }
          ],
          "title" : "Weekend ideas",
          "version" : 1
        }
        """
        let deck = try PlaceDeck.read(Data(json.utf8))
        XCTAssertEqual(deck.title, "Weekend ideas")
        XCTAssertEqual(deck.places.map(\.name), ["Holland Park", "Mystery Spot"])
        XCTAssertEqual(deck.places[0].location, GeoPoint(lat: 39.9581, lon: -86.0156))
        XCTAssertEqual(deck.places[0].note, "Try the splash pad")
        XCTAssertNil(deck.places[1].location)
    }

    func testForgivingFieldNames() throws {
        let json = """
        {"name":"Date night","cards":[
          {"title":"Ritz Charles","notes":"Dinner","location":{"latitude":39.97,"longitude":-86.12}},
          {"title":"Conner Prairie","description":"Lights","latitude":"39.9825","lng":"-86.0274"},
          {"note":"no name, skipped"}
        ]}
        """
        let deck = try PlaceDeck.read(Data(json.utf8))
        XCTAssertEqual(deck.title, "Date night")
        XCTAssertEqual(deck.places.map(\.name), ["Ritz Charles", "Conner Prairie"])
        XCTAssertEqual(deck.places[0].location, GeoPoint(lat: 39.97, lon: -86.12))
        XCTAssertEqual(deck.places[1].location, GeoPoint(lat: 39.9825, lon: -86.0274))
        XCTAssertEqual(deck.places[1].note, "Lights")
    }

    func testBareListUsesFallbackTitleAndUniqueIDs() throws {
        let json = #"[{"name":"Park","id":"a"},{"name":"Park","id":"a"}]"#
        let deck = try PlaceDeck.read(Data(json.utf8), fallbackTitle: "From Files")
        XCTAssertEqual(deck.title, "From Files")
        XCTAssertEqual(Set(deck.places.map(\.id)).count, 2)
    }

    func testRejectsFilesThatAreNotDecks() {
        XCTAssertThrowsError(try PlaceDeck.read(Data("not json".utf8))) { error in
            XCTAssertEqual(error as? PlaceDeck.ReadError, .notADeck)
        }
        XCTAssertThrowsError(try PlaceDeck.read(Data(#"{"title":"x"}"#.utf8))) { error in
            XCTAssertEqual(error as? PlaceDeck.ReadError, .notADeck)
        }
        XCTAssertThrowsError(try PlaceDeck.read(Data(#"{"places":[{"note":"x"}]}"#.utf8))) { error in
            XCTAssertEqual(error as? PlaceDeck.ReadError, .noPlaces)
        }
    }

    func testZeroZeroIsTreatedAsMissing() throws {
        let deck = try PlaceDeck.read(Data(#"{"places":[{"name":"X","lat":0,"lon":0}]}"#.utf8))
        XCTAssertNil(deck.places[0].location)
    }

    func testListStopSpeaksLikeATourStory() throws {
        let place = PlaceDeck.Place(id: "h", name: "Holland Park", note: "Try the splash pad",
                                    location: GeoPoint(lat: 39.9581, lon: -86.0156))
        let stop = try XCTUnwrap(PlaceDeck.stop(for: place, deckID: "d1", deckTitle: "Weekend ideas", radius: 400))
        XCTAssertEqual(stop.category, .mylist)
        XCTAssertEqual(stop.kind, .poi)
        XCTAssertEqual(stop.radius, 400)
        XCTAssertEqual(stop.id, "list:d1:h")
        let script = Script.arrival(stop, side: .left, distance: 380, course: 0)
        XCTAssertEqual(script, "Coming up on your left: Holland Park. Try the splash pad. From your list: Weekend ideas.")
        XCTAssertNil(PlaceDeck.stop(for: PlaceDeck.Place(id: "x", name: "X"), deckID: "d1", deckTitle: "T", radius: 400))
    }

    func testListStopTriggersAndCanBeMuted() throws {
        let place = PlaceDeck.Place(id: "h", name: "Holland Park", location: GeoPoint(lat: 39.9581, lon: -86.0156))
        let stop = try XCTUnwrap(PlaceDeck.stop(for: place, deckID: "d1", deckTitle: "Weekend ideas", radius: 400))
        let fix = Fix(point: GeoPoint(lat: 39.9560, lon: -86.0156), course: 0, speed: 15, time: Date())
        var engine = TriggerEngine(settings: TriggerSettings(), played: [:])
        XCTAssertEqual(engine.next(stops: [stop], fix: fix)?.stop.id, stop.id)
        engine = TriggerEngine(settings: TriggerSettings(), played: [:])
        engine.settings.mutedCategories = [.mylist]
        XCTAssertNil(engine.next(stops: [stop], fix: fix))
    }
}
