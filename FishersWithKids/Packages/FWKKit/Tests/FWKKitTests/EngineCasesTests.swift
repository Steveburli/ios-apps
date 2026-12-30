import XCTest
@testable import FWKKit

/// The cases in `engine-cases.json` were made by running the website's own code.
/// The port must give the same cards in the same order.
final class EngineCasesTests: XCTestCase {
    struct File: Decodable { let cases: [Case] }

    struct Case: Decodable {
        struct Expected: Decodable, Equatable {
            let id: String
            let open: Int
            let status: String
            let drive: Int?
        }
        let name: String
        let who: [String]
        let what: String
        let when: String
        let date: String
        let part: String
        let `where`: GeoPoint
        let today: String
        let minute: Int
        let badWeather: Bool
        let faith: String
        let free: Bool
        let indoors: Bool
        let stroller: Bool
        let maxDrive: Int?
        let homeBy: Int?
        let never: [String]
        let recent: [String]
        let expected: [Expected]
    }

    func testEveryCaseMatchesTheSite() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "engine-cases", withExtension: "json"))
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        XCTAssertGreaterThanOrEqual(file.cases.count, 30)
        let catalog = try Catalog.load()

        for one in file.cases {
            let today = try XCTUnwrap(Day(one.today))
            let now = LocalTime.date(today, minute: one.minute)
            var when: When
            switch one.when {
            case "now": when = .rightNow
            case "today": when = .today
            case "week": when = .week
            case "weekend": when = .weekend
            default:
                let day = try XCTUnwrap(Day(one.date))
                if let part = DayPart(rawValue: ["am": "morning", "pm": "afternoon", "eve": "evening"][one.part] ?? "") {
                    when = .custom(day: LocalTime.date(day, minute: 720), part: part)
                } else {
                    XCTAssertEqual(day, today.adding(1), "\(one.name): a date with no part is Tomorrow")
                    when = .tomorrow
                }
            }
            let query = Query(
                who: Set(one.who.compactMap(AgeBand.init(rawValue:))),
                what: one.what == "surprise" ? .surprise : .category(PlaceCategory(one.what)),
                when: when,
                origin: Origin(kind: .map, label: "test", point: one.where),
                refine: Refine(freeOnly: one.free, indoorsOnly: one.indoors, strollerOnly: one.stroller,
                               maxDrive: one.maxDrive, homeBy: one.homeBy),
                faith: one.faith)
            let weather = one.badWeather ? Weather(temperature: 20, wet: true) : nil
            let cards = Engine(catalog: catalog, now: now, weather: weather)
                .deck(query, never: Set(one.never), recent: Set(one.recent))
            let got = cards.map { Case.Expected(id: $0.id, open: $0.open.level, status: $0.open.text, drive: $0.drive) }
            XCTAssertEqual(got, one.expected, one.name)
        }
    }
}
