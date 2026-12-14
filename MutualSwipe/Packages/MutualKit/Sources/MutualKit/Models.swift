import Foundation

/// A new random ID: 32 lowercase hex characters, safe as a CloudKit record name.
public func makeID() -> String {
    UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
}

public enum DeckKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case dates, recipes, movies, restaurants, travel, outings, household, purchases, other

    public var id: Self { self }

    public var label: String {
        switch self {
        case .dates: return "Date night"
        case .recipes: return "Recipe"
        case .movies: return "Movie"
        case .restaurants: return "Restaurant"
        case .travel: return "Trip"
        case .outings: return "Day outing"
        case .household: return "Household"
        case .purchases: return "Purchase"
        case .other: return "Idea"
        }
    }

    public var plural: String {
        switch self {
        case .dates: return "Date nights"
        case .recipes: return "Recipes"
        case .movies: return "Movies"
        case .restaurants: return "Restaurants"
        case .travel: return "Travel"
        case .outings: return "Day outings"
        case .household: return "Household"
        case .purchases: return "Purchases"
        case .other: return "Ideas"
        }
    }

    /// Placeholder for "Quick facts".
    public var hint: String {
        switch self {
        case .dates: return "Cost · time · where"
        case .recipes: return "Cuisine · cook time"
        case .movies: return "Year · genre · runtime"
        case .restaurants: return "Cuisine · area · price"
        case .travel: return "Region · best season"
        case .outings: return "Where · how long · cost"
        case .household: return "Who does it · how long"
        case .purchases: return "Price · where to buy"
        case .other: return "A few quick facts"
        }
    }

    /// Placeholder for a card title.
    public var example: String {
        switch self {
        case .dates: return "Sunset picnic"
        case .recipes: return "Thai green curry"
        case .movies: return "Past Lives"
        case .restaurants: return "Name of the place"
        case .travel: return "Kyoto in the fall"
        case .outings: return "Zoo morning"
        case .household: return "Clean out the garage"
        case .purchases: return "New couch"
        case .other: return "Name it"
        }
    }

    /// The question a round on this kind of deck starts with.
    public var roundQuestion: String {
        switch self {
        case .recipes, .restaurants: return "Which do you want tonight?"
        case .movies: return "What are we watching tonight?"
        case .household: return "What do we tackle first?"
        case .purchases: return "Which one should we buy?"
        case .outings: return "Where should we go?"
        case .travel: return "Where should we go next?"
        case .dates, .other: return Rounds.defaultQuestion
        }
    }
}

/// The tabs across the top of the home screen. Each one shows the decks of a
/// few kinds; All shows everything, including decks nobody has sorted yet.
/// A deck's category comes from its `kind`, so this adds no iCloud fields.
/// Older app versions read a kind they don't know as "Ideas".
public enum DeckCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case all, meals, movies, household, outings, travel, purchases

    public var id: Self { self }

    public var label: String {
        switch self {
        case .all: return "All"
        case .meals: return "Meals"
        case .movies: return "Movies"
        case .household: return "Household"
        case .outings: return "Day outings"
        case .travel: return "Travel"
        case .purchases: return "Purchases"
        }
    }

    public var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .meals: return "fork.knife"
        case .movies: return "film"
        case .household: return "house"
        case .outings: return "sun.max"
        case .travel: return "airplane"
        case .purchases: return "bag"
        }
    }

    /// The deck kinds that show under this tab.
    public var kinds: [DeckKind] {
        switch self {
        case .all: return DeckKind.allCases
        case .meals: return [.recipes, .restaurants]
        case .movies: return [.movies]
        case .household: return [.household]
        case .outings: return [.outings, .dates]
        case .travel: return [.travel]
        case .purchases: return [.purchases]
        }
    }

    /// The kind a new deck made from this tab gets.
    public var defaultKind: DeckKind? {
        self == .all ? nil : kinds.first
    }

    public func contains(_ kind: DeckKind) -> Bool {
        kinds.contains(kind)
    }

    /// The tab a deck of this kind sorts under, or nil for unsorted ("Ideas").
    public static func of(_ kind: DeckKind) -> DeckCategory? {
        allCases.first { $0 != .all && $0.contains(kind) }
    }
}

/// The four swipes.
public enum Vote: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Swipe up: super like.
    case love = "super"
    /// Swipe right.
    case like
    /// Swipe left: reject.
    case nope
    /// Swipe down: super reject. It also takes the card out of everyone else's stack.
    case never = "veto"

    public var id: Self { self }

    public var label: String {
        switch self {
        case .love: return "Love"
        case .like: return "Like"
        case .nope: return "Nope"
        case .never: return "Never"
        }
    }

    public var stamp: String {
        switch self {
        case .love: return "LOVE IT"
        case .like: return "LIKE"
        case .nope: return "NOPE"
        case .never: return "NEVER"
        }
    }

    public var long: String {
        switch self {
        case .love: return "Super like"
        case .like: return "Like"
        case .nope: return "Reject"
        case .never: return "Super reject"
        }
    }

    // In a round the down swipe means "not tonight": it only hides the card
    // until the next round. The vote itself is stored the same way.

    public func label(round: Bool) -> String {
        round && self == .never ? "Not tonight" : label
    }

    public func stamp(round: Bool) -> String {
        round && self == .never ? "NOT TONIGHT" : stamp
    }

    public func long(round: Bool) -> String {
        round && self == .never ? "Not tonight" : long
    }
}

/// People who swipe together. Each group is one iCloud record zone, shared
/// as a whole, so everyone invited sees every deck in it.
public struct SwipeGroup: Identifiable, Codable, Equatable, Sendable {
    /// The zone name.
    public var id: String
    /// The zone owner's CloudKit user record name, or `CKCurrentUserDefaultName` for your own.
    public var ownerName: String
    public var name: String
    public var isOwned: Bool
    public var isShared = false
    /// Names of the people the group is shared with, when known.
    public var participants: [String] = []
    /// You were invited without permission to make changes.
    public var readOnly = false
    /// Anyone with the link or QR code can join. Optional so older saved files still load.
    public var openToAnyone: Bool?
    public var createdAt: Date
    /// CloudKit's archived system fields for the group record.
    public var systemFields: Data?

    public init(id: String, ownerName: String, name: String, isOwned: Bool, createdAt: Date) {
        self.id = id
        self.ownerName = ownerName
        self.name = name
        self.isOwned = isOwned
        self.createdAt = createdAt
    }
}

public struct Deck: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var groupID: String
    public var title: String
    public var kind: DeckKind
    public var blurb: String
    public var createdAt: Date
    /// Cards the group marked as decided, oldest first. Optional so older saved files still load.
    public var decided: [String]?
    /// When a card was last marked decided, and by whom, for the "just decided" banner.
    public var decidedAt: Date?
    public var decidedBy: String?
    /// The card the spinner landed on, shared so every phone shows the same winner.
    public var spinCardID: String?
    public var spinAt: Date?
    /// The round running now, if any. Empty or nil means no round. Rounds are
    /// quick picks for right now that start fresh each time; vetting votes stay.
    public var roundID: String?
    public var roundQuestion: String?
    public var roundStartedAt: Date?
    /// The cards in this round, picked when it started.
    public var roundCards: [String]?
    /// Words a chained round narrows to, like the category picked one step before.
    public var roundFilter: [String]?
    /// Decks still to come in a chain, in order.
    public var roundChain: [String]?
    /// Each round's winner, oldest first.
    public var roundHistory: [RoundResult]?
    /// Questions people answer before they swipe, like flight times for a trip.
    public var questions: [FormQuestion]?
    public var systemFields: Data?

    public var decidedCards: [String] { decided ?? [] }

    public var formQuestions: [FormQuestion] { questions ?? [] }

    /// The ID of the round running now, or nil.
    public var activeRound: String? {
        guard let roundID, !roundID.isEmpty else { return nil }
        return roundID
    }

    public init(id: String = makeID(), groupID: String, title: String, kind: DeckKind, blurb: String, createdAt: Date) {
        self.id = id
        self.groupID = groupID
        self.title = title
        self.kind = kind
        self.blurb = blurb
        self.createdAt = createdAt
    }
}

public struct Card: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var groupID: String
    public var deckID: String
    public var title: String
    /// "Quick facts".
    public var subtitle: String
    public var details: String
    public var tags: [String]
    /// An http(s) link, or empty.
    public var link: String
    public var order: Double
    public var createdAt: Date
    /// Set when someone marked the card "Never, for good". It's out of every
    /// round and every stack, for everyone, until someone brings it back.
    public var retiredAt: Date?
    public var retiredBy: String?
    /// When it happens, for event cards with a set time. Optional.
    public var startsAt: Date?
    /// True once someone took a card's time off, so the empty value still
    /// reaches the server.
    public var timeCleared: Bool?
    /// Set for an itinerary card: a few stops with times, a map and photos.
    public var plan: Itinerary?
    public var systemFields: Data?

    public var isRetired: Bool { retiredAt != nil }
    /// Whether the card's record carries a `startsAt` field. Cards that never
    /// had a time save exactly as before.
    public var writesTime: Bool { startsAt != nil || timeCleared == true }

    public init(id: String = makeID(), groupID: String, deckID: String, draft: CardDraft, order: Double, createdAt: Date) {
        self.id = id
        self.groupID = groupID
        self.deckID = deckID
        self.title = draft.title
        self.subtitle = draft.subtitle
        self.details = draft.details
        self.tags = draft.tags
        self.link = draft.link
        self.startsAt = draft.startsAt
        self.plan = draft.plan
        self.order = order
        self.createdAt = createdAt
    }
}

/// Someone who swipes. Several people can share one phone and switch between turns.
public struct Player: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var groupID: String
    public var name: String
    /// 0–7, an index into the player colors.
    public var color: Int
    public var createdAt: Date
    public var systemFields: Data?

    public init(id: String = makeID(), groupID: String, name: String, color: Int, createdAt: Date) {
        self.id = id
        self.groupID = groupID
        self.name = name
        self.color = color
        self.createdAt = createdAt
    }

    /// The first color no one in the group has yet.
    public static func nextColor(after players: [Player]) -> Int {
        let used = Set(players.map(\.color))
        return (0..<8).first { !used.contains($0) } ?? players.count % 8
    }
}

/// One person's swipe on one card. Each is its own record, so two people
/// swiping at once never overwrite each other.
public struct Pick: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var groupID: String
    public var deckID: String
    public var cardID: String
    public var playerID: String
    public var vote: Vote
    public var updatedAt: Date
    /// The round this vote belongs to. Nil is a vetting vote.
    public var roundID: String?
    public var systemFields: Data?

    public init(groupID: String, deckID: String, cardID: String, playerID: String, vote: Vote, updatedAt: Date,
                roundID: String? = nil) {
        self.id = Pick.id(cardID: cardID, playerID: playerID, roundID: roundID)
        self.roundID = roundID
        self.groupID = groupID
        self.deckID = deckID
        self.cardID = cardID
        self.playerID = playerID
        self.vote = vote
        self.updatedAt = updatedAt
    }

    public static func id(cardID: String, playerID: String, roundID: String? = nil) -> String {
        guard let roundID else { return "pick_\(cardID)_\(playerID)" }
        return "pick_\(cardID)_\(playerID)_r\(roundID)"
    }
}

extension Array where Element == Card {
    /// The order cards are swiped in: as added.
    public func inSwipeOrder() -> [Card] {
        sorted { a, b in
            if a.order != b.order { return a.order < b.order }
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
            return a.id < b.id
        }
    }
}
