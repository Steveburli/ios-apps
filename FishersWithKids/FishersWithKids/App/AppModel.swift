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
    let catalog: Catalog
    private let defaults: UserDefaults
    private let clock: () -> Date

    // The sentence being built. `editing` is the blank on screen; nil is the last screen.
    var who: Set<AgeBand> = []
    var what: What?
    var when: When?
    var origin: Origin?
    var refine = Refine()
    var editing: Slot? = .who
    var badWeather: Bool

    // The deck in play.
    private(set) var cards: [Candidate] = []
    private(set) var ballot = Ballot(cards: [])
    private var votedOrder: [String] = []
    var solo = false

    // The pick.
    private(set) var pick: Candidate?
    var secondIndex = 0
    var skipSecond = false

    private(set) var never: Set<String>
    private(set) var outings: [PastOuting]
    private(set) var lastQuery: Query?

    private enum Key {
        static let never = "fwk.never.v1"
        static let outings = "fwk.outings.v1"
        static let last = "fwk.last.v1"
    }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.clock = now
        catalog = (try? FolderPlaceSource.bundled.load()) ?? Catalog(places: [])
        never = Set(defaults.stringArray(forKey: Key.never) ?? [])
        outings = Self.read([PastOuting].self, Key.outings, defaults) ?? []
        lastQuery = Self.read(Query.self, Key.last, defaults)
        // No forecast in version 1: winter counts as bad weather until you say otherwise.
        badWeather = [12, 1, 2].contains(LocalTime.calendar.component(.month, from: now()))
    }

    var now: Date { clock() }

    private static func read<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    // MARK: The sentence

    var query: Query? {
        guard !who.isEmpty, let what, let when, let origin else { return nil }
        return Query(who: who, what: what, when: when, origin: origin, refine: refine)
    }

    var sentence: [SentencePart] {
        Sentence.parts(who: who, what: what, when: when, origin: origin)
    }

    /// After a blank is filled, the next empty one, or the last screen.
    func advance() {
        if who.isEmpty { editing = .who }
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
        what = query.what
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
        what = nil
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

    func showDeck() {
        guard let query else { return }
        lastQuery = query
        write(query, Key.last)
        deal(Ranker.deck(catalog.places, query: query, now: now, badWeather: badWeather, never: never))
    }

    private func deal(_ deck: [Candidate]) {
        cards = deck
        ballot = Ballot(cards: deck.map(\.id))
        votedOrder = []
        solo = false
        pick = nil
        stage = .deck
    }

    func swipeAgain() {
        deal(cards.filter { !never.contains($0.id) })
    }

    func card(_ id: String) -> Candidate? {
        cards.first { $0.id == id }
    }

    /// What "Widen it" would do. `fresh` leaves out places already swiped.
    func widened(fresh: Bool) -> Ranker.Widened? {
        guard let query else { return nil }
        let out = fresh ? never.union(ballot.cards) : never
        let time = now
        let same = Ranker.deck(catalog.places, query: query, now: time, badWeather: badWeather, never: out)
        if fresh && same.count >= Ranker.fewCards {
            return Ranker.Widened(query: query, changes: ["more places"], count: same.count)
        }
        if let wider = Ranker.widen(catalog.places, query: query, now: time, badWeather: badWeather, never: out) {
            return wider
        }
        return fresh && !same.isEmpty ? Ranker.Widened(query: query, changes: ["more places"], count: same.count) : nil
    }

    func widen(fresh: Bool) {
        guard let wider = widened(fresh: fresh) else { return }
        let out = fresh ? never.union(ballot.cards) : never
        fill(from: wider.query)
        deal(Ranker.deck(catalog.places, query: wider.query, now: now, badWeather: badWeather, never: out))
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

    func choose(_ candidate: Candidate) {
        pick = candidate
        secondIndex = 0
        skipSecond = false
        let outing = PastOuting(placeID: candidate.id, name: candidate.place.name, date: candidate.plan.arrive)
        outings.removeAll { $0.placeID == outing.placeID && LocalTime.calendar.isDate($0.date, inSameDayAs: outing.date) }
        outings.insert(outing, at: 0)
        write(outings, Key.outings)
        stage = .itinerary
    }

    func removeOutings(at offsets: IndexSet) {
        outings.remove(atOffsets: offsets)
        write(outings, Key.outings)
    }

    var secondOptions: [Place] {
        guard let pick else { return [] }
        return Outing.halfDayOptions(after: pick.place, leaving: pick.plan.leavePlace, kids: who,
                                     catalog: catalog, never: never)
    }

    var secondStop: Place? {
        let options = secondOptions
        guard !skipSecond, !options.isEmpty else { return nil }
        return options[secondIndex % options.count]
    }
}
