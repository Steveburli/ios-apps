import FWKKit
import Foundation
import Observation
import SwiftUI

/// Everything the app remembers, all on this phone.
@MainActor
@Observable
final class AppModel {
    enum Stage { case builder, deck, handoff, second, results, itinerary }

    var stage: Stage = .builder
    private(set) var catalog: Catalog
    private let defaults: UserDefaults
    private let clock: () -> Date
    /// Off in screenshots, so nothing is fetched and the pictures don't change.
    let online: Bool

    // The sentence being built. `editing` is the blank on screen; nil is the last screen.
    var who: Set<AgeBand> = []
    var whoDone = false
    var what: What?
    var faith = ""
    var when: When?
    var origin: Origin?
    var refine = Refine()
    var editing: Slot? = .who

    // The deck in play.
    private(set) var cards: [Candidate] = []
    private(set) var ballot = Ballot(cards: [])
    /// The sentence the cards were dealt from.
    private(set) var played = Query(who: [])
    private var votedOrder: [String] = []
    var solo = false

    // The pick.
    private(set) var pick: Candidate?
    var secondIndex = 0
    var skipSecond = false
    var pairIndex = 0

    private(set) var never: Set<String>
    private(set) var outings: [PastOuting]
    private(set) var lastQuery: Query?

    /// Today's weather and the days ahead, for the town you're starting from.
    private(set) var forecast: Forecast?

    private enum Key {
        static let never = "fwk.never.v1"
        static let outings = "fwk.outings.v1"
        static let last = "fwk.last.v1"
    }

    static var updater: DataUpdater {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DataUpdater(folder: support.appendingPathComponent("data", isDirectory: true))
    }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }, online: Bool = true) {
        self.defaults = defaults
        self.clock = now
        self.online = online
        do {
            catalog = try Catalog.load(updates: online ? Self.updater.active : nil)
        } catch {
            // The bundled files are checked by the tests; without them there is no app.
            fatalError("The bundled data didn't load: \(error)")
        }
        never = Set(defaults.stringArray(forKey: Key.never) ?? [])
        outings = Self.read([PastOuting].self, Key.outings, defaults) ?? []
        lastQuery = Self.read(Query.self, Key.last, defaults)
    }

    var now: Date { clock() }

    var engine: Engine {
        Engine(catalog: catalog, now: now, weather: forecast?.current)
    }

    private static func read<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    /// Fetches any newer data from the website. Quietly does nothing offline.
    func checkForNewData() async {
        guard online else { return }
        let updater = Self.updater
        if await updater.update(), let fresh = try? Catalog.load(updates: updater.active) {
            catalog = fresh
        }
    }

    /// Weather for the starting town. The only thing sent is the rounded spot.
    func checkWeather() async {
        guard online, let origin else { return }
        forecast = await WeatherService.forecast(near: origin.point) ?? forecast
    }

    // MARK: The sentence

    var query: Query? {
        guard whoDone, let what, let when, let origin else { return nil }
        return Query(who: who, what: what, when: when, origin: origin, refine: refine, faith: faith)
    }

    var sentence: [SentencePart] {
        Sentence.parts(who: who, what: what, when: when, origin: origin,
                       labels: catalog.index.categories, whoDone: whoDone)
    }

    /// "Playground", "Splash pad".
    func title(_ category: PlaceCategory) -> String {
        var label = catalog.label(category)
        for lead in ["To a ", "To an ", "To the ", "To "] where label.hasPrefix(lead) {
            label = String(label.dropFirst(lead.count))
            break
        }
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    /// The first kind a place is listed under.
    func category(of place: Place) -> PlaceCategory {
        PlaceCategory(place.cats.first ?? "")
    }

    /// After a blank is filled, the next empty one, or the last screen.
    func advance() {
        if !whoDone { editing = .who }
        else if what == nil { editing = .what }
        else if when == nil { editing = .when }
        else if origin == nil { editing = .place }
        else { editing = nil }
    }

    func edit(_ slot: Slot) {
        editing = slot
        stage = .builder
    }

    private func fill(from query: Query) {
        who = query.who
        whoDone = true
        what = query.what
        faith = query.faith
        when = query.when.current(now: now)
        origin = query.origin
        refine = query.refine
        editing = nil
    }

    func useLastTime() {
        if let lastQuery { fill(from: lastQuery) }
    }

    func startOver() {
        who = []
        whoDone = false
        what = nil
        faith = ""
        when = nil
        origin = nil
        refine = Refine()
        editing = .who
        cards = []
        ballot = Ballot(cards: [])
        pick = nil
        stage = .builder
    }

    // MARK: The deck

    /// Picked in the last two weeks: still offered, but at the back.
    private var recent: Set<String> {
        let cutoff = now.addingTimeInterval(-14 * 24 * 3600)
        return Set(outings.filter { $0.date > cutoff }.map(\.placeID))
    }

    func showDeck() {
        guard let query else { return }
        lastQuery = query
        write(query, Key.last)
        deal(query, engine.deck(query, never: never, recent: recent))
    }

    private func deal(_ query: Query, _ deck: [Candidate]) {
        played = query
        cards = deck
        ballot = Ballot(cards: deck.map(\.id))
        votedOrder = []
        solo = false
        pick = nil
        stage = .deck
    }

    func swipeAgain() {
        deal(played, cards.filter { !never.contains($0.id) })
    }

    func card(_ id: String) -> Candidate? {
        cards.first { $0.id == id }
    }

    /// What "Widen it" would do. `fresh` leaves out places already swiped.
    func widened(fresh: Bool) -> Engine.Widened? {
        let out = fresh ? never.union(ballot.cards) : never
        let same = engine.deck(played, never: out, recent: recent).count
        let more = Engine.Widened(query: played, changes: ["more places"], count: same)
        if fresh && same >= Engine.fewCards { return more }
        if let wider = engine.widen(played, never: out, recent: recent) { return wider }
        return fresh && same > 0 ? more : nil
    }

    func widen(fresh: Bool) {
        guard let wider = widened(fresh: fresh) else { return }
        let out = fresh ? never.union(ballot.cards) : never
        fill(from: wider.query)
        deal(wider.query, engine.deck(wider.query, never: out, recent: recent))
    }

    // MARK: Swiping

    var queue: [Candidate] {
        let ids = stage == .second ? ballot.secondQueue : ballot.firstQueue
        return ids.compactMap(card)
    }

    var swipeTotal: Int {
        stage == .second ? ballot.shortlist.count : ballot.cards.count
    }

    var canUndo: Bool { !votedOrder.isEmpty }

    func vote(_ vote: Vote, on id: String) {
        if stage == .second {
            guard vote != .never else { return }
            ballot.second[id] = vote
        } else {
            ballot.first[id] = vote
            if vote == .never {
                never.insert(id)
                saveNever()
            }
        }
        votedOrder.append(id)
        if queue.isEmpty { finishRound() }
    }

    private func finishRound() {
        votedOrder = []
        if stage == .second {
            stage = .results
        } else if !ballot.shortlist.isEmpty {
            stage = .handoff
        } else {
            // Nothing to hand over.
            solo = true
            stage = .results
        }
    }

    func undo() {
        guard let id = votedOrder.popLast() else { return }
        if stage == .second {
            ballot.second[id] = nil
        } else {
            if ballot.first[id] == .never {
                never.remove(id)
                saveNever()
            }
            ballot.first[id] = nil
        }
    }

    func startSecondRound() {
        votedOrder = []
        stage = .second
    }

    func justMe() {
        solo = true
        stage = .results
    }

    var outcomes: [Outcome] {
        solo ? Results.solo(ballot) : Results.both(ballot)
    }

    // MARK: Hidden places

    var hiddenPlaces: [Place] {
        never.compactMap(catalog.place).sorted { $0.name < $1.name }
    }

    func restore(_ id: String) {
        never.remove(id)
        saveNever()
        if ballot.first[id] == .never {
            ballot.first[id] = nil
            votedOrder.removeAll { $0 == id }
        }
    }

    private func saveNever() {
        defaults.set(never.sorted(), forKey: Key.never)
    }

    // MARK: The outing

    func plan(_ card: Candidate) -> VisitPlan {
        Outing.visit(card, query: played, engine: engine)
    }

    func choose(_ candidate: Candidate) {
        pick = candidate
        secondIndex = 0
        pairIndex = 0
        skipSecond = false
        let outing = PastOuting(placeID: candidate.id, name: candidate.place.name, date: plan(candidate).arrive)
        outings.removeAll { $0.placeID == outing.placeID && LocalTime.calendar.isDate($0.date, inSameDayAs: outing.date) }
        outings.insert(outing, at: 0)
        write(outings, Key.outings)
        stage = .itinerary
    }

    func removeOutings(at offsets: IndexSet) {
        outings.remove(atOffsets: offsets)
        write(outings, Key.outings)
    }

    func secondOptions(after card: Candidate) -> [(place: Place, category: PlaceCategory, drive: Int)] {
        Outing.halfDayOptions(after: card, query: played, engine: engine, never: never)
    }

    var secondStop: (place: Place, category: PlaceCategory, drive: Int)? {
        guard let pick, !skipSecond else { return nil }
        let options = secondOptions(after: pick)
        return options.isEmpty ? nil : options[secondIndex % options.count]
    }

    /// "Pairs well with" from the site's walking routes.
    func pairings(for place: Place) -> [Pairing] {
        catalog.pairs[place.id] ?? []
    }

    func route(through place: Place) -> WalkRoute? {
        catalog.routes.first { $0.stops(at: place.id) }
    }
}
