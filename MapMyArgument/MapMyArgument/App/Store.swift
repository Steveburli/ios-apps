import SwiftUI
import Observation
import ArgumentKit

/// Where the app's screens are.
enum Route: Hashable {
    case map(String)
    case build
    case edit(String, EditPart)
    case rate
    case compare
    case how
}

/// What to change about a finished map.
enum EditPart: Hashable {
    case position, sources
}

/// A friend's map I'm partway through rating: theirs, and my answers so far.
struct Rating: Codable, Identifiable {
    var theirs: ArgumentMap
    var mine: ArgumentMap
    var step = 0
    var id: String { theirs.id }
}

/// An answer to a map that was built somewhere else.
struct AnswerToAnotherMap: LocalizedError {
    let author: String
    var errorDescription: String? {
        "This is \(author.isEmpty ? "a friend" : author)'s answer to a map that isn't on this phone. Open it where you built the map, like the website."
    }
}

/// Two maps side by side. `canAdopt` is true when `mine` is my own map (so their reasons
/// and agreement can be added to it); `reply` is true when `mine` is my rating of their map, to send back.
struct Comparison {
    var mine: ArgumentMap
    var theirs: ArgumentMap
    var meLabel = "You"
    var canAdopt = false
    var reply = false
}

/// Owns the maps and saves them as JSON in UserDefaults (`maps.v1`). Nothing leaves the
/// phone unless the person shares a code.
@Observable
final class Store {
    /// Mine, including my ratings of friends' maps.
    var maps: [ArgumentMap] = []
    /// Maps friends sent me. I can test them but not change them.
    var friends: [ArgumentMap] = []
    /// Friends' maps I've started rating, kept so they survive the app closing.
    var ratings: [Rating] = []
    /// The last answers to "which sources do you trust?", used to start each new map.
    var trust: [String: Trust] = [:]
    var name = ""
    /// The new map being built, kept so it survives the app closing. Changing a finished map never touches it.
    var draft: ArgumentMap?
    var draftStep = 0

    var path: [Route] = []
    var ratingID = ""
    var comparison: Comparison?
    /// Why a link that was just opened didn't work, for an alert.
    var linkError = ""

    /// The rating on screen.
    var rating: Rating? {
        get { ratings.first { $0.id == ratingID } }
        set {
            guard let newValue, let i = ratings.firstIndex(where: { $0.id == ratingID }) else { return }
            ratings[i] = newValue
            save()
        }
    }

    private let key = "maps.v1"
    private let saves: Bool

    struct Saved: Codable {
        var maps: [ArgumentMap]
        var trust: [String: Trust]
        var name: String
        var draft: ArgumentMap?
        var draftStep: Int
        var friends: [ArgumentMap]?
        var ratings: [Rating]?
    }

    init(saves: Bool = true) {
        self.saves = saves
        guard saves, let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        maps = saved.maps
        trust = saved.trust
        name = saved.name
        draft = saved.draft
        draftStep = saved.draftStep
        friends = saved.friends ?? []
        ratings = saved.ratings ?? []
    }

    func save() {
        guard saves else { return }
        let saved = Saved(maps: maps, trust: trust, name: name, draft: draft, draftStep: draftStep,
                          friends: friends, ratings: ratings)
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: Maps

    func map(_ id: String) -> ArgumentMap? {
        if id == Catalog.example.id { return Catalog.example }
        return maps.first { $0.id == id } ?? friends.first { $0.id == id }
    }

    func isFriend(_ id: String) -> Bool { friends.contains { $0.id == id } }

    /// My finished rating of a friend's map, if there is one.
    func myRating(of id: String) -> ArgumentMap? { maps.first { $0.basedOn == id } }

    func isExample(_ id: String) -> Bool { id == Catalog.example.id }

    /// Scores a map, counting the other maps its reasons rest on.
    func evaluate(_ map: ArgumentMap) -> Evaluation {
        Engine.evaluate(map, in: maps)
    }

    /// My maps that have a reason resting on this one.
    func resting(on id: String) -> [ArgumentMap] {
        maps.filter { $0.id != id && $0.claims.contains { $0.link == id } }
    }

    func upsert(_ map: ArgumentMap) {
        var map = map
        map.updated = Ids.now()
        if let i = maps.firstIndex(where: { $0.id == map.id }) {
            maps[i] = map
        } else {
            maps.insert(map, at: 0)
        }
        save()
    }

    func delete(_ id: String) {
        maps.removeAll { $0.id == id }
        friends.removeAll { $0.id == id }
        save()
    }

    /// A binding that edits a saved map in place.
    func binding(for id: String) -> Binding<ArgumentMap> {
        Binding(
            get: { self.map(id) ?? ArgumentMap(id: id) },
            set: { self.upsert($0) })
    }

    /// A binding to the map being built.
    var draftBinding: Binding<ArgumentMap> {
        Binding(
            get: { self.draft ?? ArgumentMap() },
            set: { self.draft = $0; self.save() })
    }

    // MARK: Building

    /// Whether there's an unfinished map worth keeping.
    var hasDraft: Bool {
        guard let draft else { return false }
        return !draft.topic.trimmingCharacters(in: .whitespaces).isEmpty || !draft.claims.isEmpty
    }

    func startDraft(topic: String = "") {
        draft = ArgumentMap(topic: topic, thesis: topic, stance: .for, author: name, trust: trust)
        draftStep = 0
        save()
    }

    /// Saves the finished draft as a map and returns its id.
    func construct() -> String? {
        guard var map = draft else { return nil }
        map.claims.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if map.author.isEmpty { map.author = name }
        upsert(map)
        draft = nil
        draftStep = 0
        save()
        return map.id
    }

    func copyExample() -> String {
        var copy = Catalog.example
        copy.id = Ids.make("map")
        copy.author = name
        copy.created = Ids.now()
        upsert(copy)
        return copy.id
    }

    // MARK: Sharing

    /// The message that sends my map: a friend taps the link to rate it on the website.
    func mapMessage(_ map: ArgumentMap) -> String {
        "I mapped my argument about “\(Engine.short(map.topic.isEmpty ? map.thesis : map.topic, 90))”. Open this to see if it stands, and tell me where you disagree: \(mapLink(map))"
    }

    func mapLink(_ map: ArgumentMap) -> String {
        var copy = map
        if !name.isEmpty { copy.author = name }
        return ShareCode.link(copy)
    }

    /// The message that sends my answers back.
    func answerMessage(_ cmp: Comparison) -> String {
        "Here's what I think of your argument about “\(Engine.short(cmp.theirs.topic.isEmpty ? cmp.theirs.thesis : cmp.theirs.topic, 90))”. Open this to see where we agree: \(ShareCode.link(cmp.mine))"
    }

    enum Received {
        case rate
        case compare
        case alreadyHave(String)
    }

    /// Opens a link or code from a friend: their answer to one of my maps (compare), a map I already
    /// have (open it), or someone else's map (rate it).
    func receive(_ code: String) throws -> Received {
        let theirs = try ShareCode.decode(code)
        if let original = maps.first(where: { $0.id == theirs.basedOn && $0.basedOn.isEmpty }) {
            comparison = Comparison(mine: original, theirs: theirs, canAdopt: true)
            return .compare
        }
        if maps.contains(where: { $0.id == theirs.id }) || isFriend(theirs.id) {
            return .alreadyHave(theirs.id)
        }
        if !theirs.basedOn.isEmpty { throw AnswerToAnotherMap(author: theirs.author) }
        startRating(theirs)
        return .rate
    }

    /// Opens a friend's map to rate, or picks up a rating that was started earlier.
    func startRating(_ theirs: ArgumentMap) {
        ratingID = theirs.id
        guard rating == nil else { return }
        var mine = theirs
        mine.id = Ids.make("map")
        mine.basedOn = theirs.id
        mine.author = name
        mine.trust = trust
        mine.stance = .unsure
        mine.counted = []
        mine.created = Ids.now()
        mine.claims = theirs.claims.map { c in
            var c = c
            c.confidence = 50
            c.familiarity = 3
            c.votes = 0
            c.counters = []
            c.disputedBy = []
            c.cloud = false
            c.sources = []
            return c
        }
        ratings.insert(Rating(theirs: theirs, mine: mine), at: 0)
        save()
    }

    func dropRating() {
        ratings.removeAll { $0.id == ratingID }
        save()
    }

    /// Saves my rating, keeps their map under From friends, and opens the comparison to send back.
    func finishRating() {
        guard var rating else { return }
        rating.mine.claims.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        rating.mine.author = name.isEmpty ? "Friend" : name
        let theirs = rating.theirs
        switch rating.mine.stance {
        case theirs.stance: rating.mine.thesis = theirs.thesis
        case .unsure: rating.mine.thesis = "Not sure: " + theirs.topic
        default: rating.mine.thesis = "Not convinced: " + (theirs.thesis.isEmpty ? theirs.topic : theirs.thesis)
        }
        upsert(rating.mine)
        if !isFriend(theirs.id) { friends.insert(theirs, at: 0) }
        dropRating()
        comparison = Comparison(mine: rating.mine, theirs: theirs, reply: true)
    }

    /// Adds one vote to each of my claims the other person agrees with, once per rating.
    func countVotes() -> Int {
        guard var comparison, comparison.canAdopt, !comparison.mine.counted.contains(comparison.theirs.id) else { return 0 }
        let result = Compare.run(comparison.mine, comparison.theirs)
        var n = 0
        for item in result.items where item.theirConfidence >= 50 {
            if let i = comparison.mine.index(of: item.mine) {
                comparison.mine.claims[i].votes += 1
                n += 1
            }
        }
        comparison.mine.counted.append(comparison.theirs.id)
        upsert(comparison.mine)
        self.comparison = comparison
        return n
    }

    /// Puts a friend's objection on my claim as a counter-argument I haven't answered yet.
    func add(_ objection: Objection) {
        guard var comparison, comparison.canAdopt,
              Objection.list(owner: comparison.mine, rating: comparison.theirs)
                .contains(where: { $0.claim == objection.claim && $0.text == objection.text && !$0.known }),
              let i = comparison.mine.index(of: objection.claim) else { return }
        comparison.mine.claims[i].counters.append(Counter(text: objection.text))
        upsert(comparison.mine)
        self.comparison = comparison
    }

    func adopt(_ claimID: String) {
        guard var comparison, comparison.canAdopt,
              var claim = comparison.theirs.claims.first(where: { $0.id == claimID }) else { return }
        claim.id = Ids.make("c")
        claim.parent = nil
        claim.confidence = 50
        claim.votes = 1
        claim.counters = []
        claim.disputedBy = []
        comparison.mine.claims.append(claim)
        upsert(comparison.mine)
        self.comparison = comparison
    }
}

extension Binding where Value == ArgumentMap {
    /// A binding to one claim inside the map.
    func claim(_ id: String) -> Binding<Claim> {
        Binding<Claim>(
            get: { self.wrappedValue.claims.first { $0.id == id } ?? Claim(id: id) },
            set: { newValue in
                var map = self.wrappedValue
                if let i = map.index(of: id) {
                    map.claims[i] = newValue
                    self.wrappedValue = map
                }
            })
    }
}
