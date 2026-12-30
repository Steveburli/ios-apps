import FWKKit
import Foundation

/// The cloud build launches the app with `-screenshots <screen>` to photograph
/// each screen with a set date: who, what, when, where, review, deck,
/// deckback, hidden, handoff, round2, results, compare, detail, itinerary or
/// outings. Nothing here runs in normal use, and it never asks for location.
enum Screenshots {
    static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshots"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }()

    /// A model with throwaway storage, on a June Saturday so seasonal places are open.
    @MainActor
    static func makeModel() -> AppModel? {
        guard let screen else { return nil }
        let suite = "screenshots"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let now = LocalTime.calendar.date(from: DateComponents(year: 2026, month: 6, day: 13, hour: 9, minute: 41)) ?? Date()
        let model = AppModel(defaults: defaults, now: { now }, online: false)

        guard screen != "who" else { return model }
        model.who = [.toddler, .grade]
        model.whoDone = true
        model.editing = .what
        if screen == "what" { return model }
        model.what = .surprise
        model.editing = .when
        if screen == "when" { return model }
        model.when = .today
        model.editing = .place
        if screen == "where" { return model }
        model.origin = .fishers
        model.editing = nil
        if screen == "review" { return model }

        model.showDeck()
        if screen == "deck" || screen == "deckback" { return model }
        if screen == "hidden" {
            if let first = model.queue.first { model.vote(.never, on: first.id) }
            model.edit(.who)
            model.editing = nil
            return model
        }

        // Round 1: love, love, like, then Nope the rest.
        let votes: [Vote] = [.love, .love, .like, .like]
        var index = 0
        while model.stage == .deck, let card = model.queue.first {
            model.vote(index < votes.count ? votes[index] : .nope, on: card.id)
            index += 1
        }
        if screen == "handoff" { return model }
        model.startSecondRound()
        if screen == "round2" { return model }
        let second: [Vote] = [.love, .love, .love, .nope]
        index = 0
        while model.stage == .second, let card = model.queue.first {
            model.vote(second[index % second.count], on: card.id)
            index += 1
        }
        if screen == "itinerary" || screen == "outings",
           let id = model.outcomes.first?.ids.first, let card = model.card(id) {
            model.choose(card)
            if screen == "outings" { model.startOver() }
        }
        return model
    }
}
