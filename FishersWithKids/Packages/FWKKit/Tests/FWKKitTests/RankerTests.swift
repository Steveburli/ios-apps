import XCTest
@testable import FWKKit

final class RankerTests: XCTestCase {
    private func ids(_ places: [Place], _ q: Query, now: Date = saturday,
                     badWeather: Bool = false, never: Set<String> = []) -> [String] {
        Ranker.deck(places, query: q, now: now, badWeather: badWeather, never: never).map(\.id)
    }

    func testDropsPlacesClosedAtTheChosenTime() {
        let places = [place("open"), place("shut", open: "06:00", close: "09:00")]
        XCTAssertEqual(ids(places, query()), ["open"])
    }

    func testTomorrowMorningUsesThatDaysHours() {
        let evening = place("evening", open: "17:00", close: "20:00")
        let morning = When.custom(day: date(2026, 6, 14), part: .morning)
        XCTAssertEqual(ids([evening, place("day")], query(when: morning)), ["day"])
    }

    func testRightNowDoesNotWaitForOpening() {
        let later = place("later", open: "11:00")
        XCTAssertEqual(ids([later], query(when: .rightNow)), [])
        XCTAssertEqual(ids([later], query(when: .today)), ["later"])
    }

    func testSeasonalPlaceIsClosedOutOfSeason() {
        let summer = place("splash", extra: ["hours": ["confirmed": true, "months": [6, 7],
                                                       "days": ["sat": ["10:00", "18:00"]]]])
        XCTAssertEqual(ids([summer], query()), ["splash"])
        XCTAssertEqual(ids([summer], query(), now: date(2027, 1, 2, 10)), [])
    }

    func testStatedAgeRuleExcludesButAgeBandsDoNot() {
        let small = place("under5", ages: [.toddler], extra: ["age_hard_limit": ["max": 5]])
        let suggested = place("suggested", ages: [.toddler])
        XCTAssertEqual(ids([small, suggested], query([.toddler, .grade])), ["suggested"])
        XCTAssertEqual(Set(ids([small, suggested], query([.toddler]))), ["under5", "suggested"])
    }

    func testTooFarAndRefineSwitches() {
        let far = place("far", lat: 40.2)
        let paid = place("paid", extra: ["cost": "$$"])
        let indoor = place("indoor", extra: ["indoor_outdoor": "indoor", "stroller_friendly": true])
        XCTAssertEqual(ids([far, indoor], query(refine: Refine(maxDrive: 15))), ["indoor"])
        XCTAssertFalse(ids([paid, indoor], query(refine: Refine(freeOnly: true))).contains("paid"))
        XCTAssertEqual(ids([paid, indoor], query(refine: Refine(indoorsOnly: true))), ["indoor"])
        XCTAssertEqual(ids([paid, indoor], query(refine: Refine(strollerOnly: true))), ["indoor"])
    }

    func testHomeByLimitsTheVisit() {
        let q = query(when: .today, refine: Refine(homeBy: 10 * 60))
        XCTAssertEqual(ids([place("a")], q), [])
        let later = query(refine: Refine(homeBy: 12 * 60))
        let card = Ranker.deck([place("a")], query: later, now: saturday).first
        XCTAssertNotNil(card)
        XCTAssertLessThanOrEqual(card!.plan.home, date(2026, 6, 13, 12, 0))
    }

    func testNeverIsGone() {
        XCTAssertEqual(ids([place("a"), place("b")], query(), never: ["a"]), ["b"])
    }

    func testConfirmedHoursComeFirstThenAgeFitThenStars() {
        let unconfirmed = place("unconfirmed", stars: 5, confirmed: false)
        let oneKid = place("oneKid", stars: 4.9, ages: [.toddler])
        let both = place("both", stars: 4.0)
        XCTAssertEqual(ids([unconfirmed, oneKid, both], query([.toddler, .grade])),
                       ["both", "oneKid", "unconfirmed"])
    }

    func testStarsAreBalancedAgainstTheDrive() {
        let near = place("near", stars: 4.5)
        let farBitBetter = place("far", stars: 4.6, lat: 40.1)
        let farMuchBetter = place("great", stars: 5.0, lat: 39.99)
        XCTAssertEqual(ids([farBitBetter, near], query()), ["near", "far"])
        XCTAssertEqual(ids([farMuchBetter, near], query()), ["great", "near"])
    }

    func testBadWeatherLiftsIndoorOnlyWhenGoingSoon() {
        let outdoor = place("outdoor", stars: 4.8)
        let indoor = place("indoor", stars: 4.0, extra: ["indoor_outdoor": "indoor"])
        XCTAssertEqual(ids([outdoor, indoor], query(), badWeather: true).first, "indoor")
        XCTAssertEqual(ids([outdoor, indoor], query(when: .tomorrow), badWeather: true).first, "outdoor")
    }

    func testSurpriseMixesCategories() {
        let playgrounds = (0..<10).map { place("p\($0)", stars: 5) }
        let libraries = (0..<10).map { place("l\($0)", .library, stars: 4) }
        let deck = Ranker.deck(playgrounds + libraries, query: query(), now: saturday)
        for category in [PlaceCategory.playground, .library] {
            XCTAssertLessThanOrEqual(deck.filter { $0.place.category == category }.count, 4)
        }
        for i in 2..<deck.count {
            XCTAssertFalse(deck[i].place.category == deck[i - 1].place.category
                           && deck[i].place.category == deck[i - 2].place.category)
        }
    }

    func testDeckIsTwelveBestFirst() {
        let many = (0..<20).map { place("p\($0)") }
        XCTAssertEqual(ids(many, query(what: .category(.playground))).count, 12)
    }

    func testWidenLoosensUntilThereAreEnough() {
        let places = [place("near")] + (0..<3).map { place("lib\($0)", .library, lat: 40.1) }
            + (0..<3).map { place("mus\($0)", .museum, lat: 40.1) }
        let q = query(what: .category(.playground), refine: Refine(maxDrive: 15))
        let widened = Ranker.widen(places, query: q, now: saturday)
        XCTAssertNotNil(widened)
        XCTAssertGreaterThanOrEqual(widened!.count, 5)
        XCTAssertNil(widened!.query.refine.maxDrive)
        XCTAssertNil(Ranker.widen([place("near")], query: query(), now: saturday))
    }

    func testAgeLinePerKid() {
        XCTAssertEqual(Ranker.ageLine(.toddler, place: place("a", ages: [])).text, "Toddler: Ages not confirmed")
        XCTAssertEqual(Ranker.ageLine(.toddler, place: place("a")).fits, true)
        XCTAssertEqual(Ranker.ageLine(.teen, place: place("a")).fits, false)
    }
}
