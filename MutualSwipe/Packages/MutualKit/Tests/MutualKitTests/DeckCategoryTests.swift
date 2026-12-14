import XCTest
@testable import MutualKit

final class DeckCategoryTests: XCTestCase {
    func testEveryKindShowsUnderAll() {
        for kind in DeckKind.allCases {
            XCTAssertTrue(DeckCategory.all.contains(kind), kind.rawValue)
        }
    }

    func testEachSortedKindHasExactlyOneTab() {
        for kind in DeckKind.allCases where kind != .other {
            let tabs = DeckCategory.allCases.filter { $0 != .all && $0.contains(kind) }
            XCTAssertEqual(tabs.count, 1, kind.rawValue)
            XCTAssertEqual(DeckCategory.of(kind), tabs.first)
        }
    }

    func testUnsortedDecksOnlyShowUnderAll() {
        XCTAssertNil(DeckCategory.of(.other))
    }

    func testTheSixTabsAndTheirKinds() {
        XCTAssertEqual(DeckCategory.allCases.map(\.label),
                       ["All", "Meals", "Movies", "Household", "Day outings", "Travel", "Purchases"])
        XCTAssertEqual(DeckCategory.of(.recipes), .meals)
        XCTAssertEqual(DeckCategory.of(.restaurants), .meals)
        XCTAssertEqual(DeckCategory.of(.dates), .outings)
        XCTAssertNil(DeckCategory.all.defaultKind)
        XCTAssertEqual(DeckCategory.purchases.defaultKind, .purchases)
    }

    /// Ready-made decks land in a tab on their own.
    func testReadyMadeDecksAreSorted() {
        for deck in Starter.decks {
            XCTAssertNotNil(DeckCategory.of(deck.kind), deck.title)
        }
    }

    /// Kinds are stored by name, so older saved decks still read back the same.
    func testStoredNamesDidNotChange() {
        XCTAssertEqual(DeckKind(rawValue: "dates"), .dates)
        XCTAssertEqual(DeckKind(rawValue: "recipes"), .recipes)
        XCTAssertEqual(DeckKind(rawValue: "other"), .other)
        XCTAssertEqual(DeckKind.household.rawValue, "household")
    }
}
