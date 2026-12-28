import Foundation

/// Where a card lands once everyone has voted.
public enum Verdict: String, CaseIterable, Sendable {
    /// Everyone said Love.
    case perfect
    /// Every vote was a Like or a Love.
    case match
    /// Someone said Love and someone said Nope.
    case debate
    /// Likes and Nopes, no Loves.
    case split
    /// Someone said Never, or everyone said Nope.
    case trash
    /// Not everyone has voted.
    case pending

    public var label: String {
        switch self {
        case .perfect: return "All love it"
        case .match: return "All like it"
        case .debate: return "Worth a pitch"
        case .split: return "Split"
        case .trash: return "Out"
        case .pending: return "Waiting on votes"
        }
    }

    /// The name written in shared results. Other apps look for these exact
    /// words (Burlison's Pantry's "Paste results from Mutual"), so they stay
    /// the same when the names on screen change.
    public var exportName: String {
        switch self {
        case .perfect: return "Super match"
        case .match: return "Match"
        case .debate: return "Worth a pitch"
        case .split: return "Split"
        case .trash: return "Trash"
        case .pending: return "Waiting on votes"
        }
    }

    /// Heading on the Results tab, worded for how many people voted.
    public func title(people n: Int) -> String {
        switch self {
        case .perfect where n == 1: return "You love it"
        case .match where n == 1: return "You like it"
        default: return label
        }
    }

    /// In a round the down swipe is "Not tonight", so Out says that instead of Never.
    public func note(round: Bool) -> String {
        switch self {
        case .perfect: return "Unanimous. Start here."
        case .match: return "Every vote was a Like or a Love."
        case .debate: return "Someone said Love and someone said Nope. Hear them out."
        case .split: return "A mix of Like and Nope, with no Love."
        case .trash: return "Someone said \(Vote.never.label(round: round)), or everyone said Nope."
        case .pending: return ""
        }
    }

    /// Split and Out start folded away.
    public var startsCollapsed: Bool {
        self == .split || self == .trash
    }

    /// The tiers in the order they're shown.
    public static let shown: [Verdict] = [.perfect, .match, .debate, .split, .trash]

    public var isMatch: Bool {
        self == .perfect || self == .match
    }
}

/// Everything the Swipe and Results tabs need for one deck.
public struct DeckState: Sendable {
    public let cards: [Card]
    /// The people who've voted on this deck, plus you, in the order they joined.
    public let participants: [String]
    /// Player ID → card ID → vote.
    public let picks: [String: [String: Vote]]
    public let groups: [Verdict: [Card]]
    /// Your remaining cards, skipping any someone else said Never to.
    public private(set) var queue: [Card]
    /// Whose stack this is (nil when nobody is picked).
    public let me: String?
    /// Player ID → cards voted.
    public let progress: [String: Int]

    public init(cards: [Card], players: [Player], picks allPicks: [Pick], me: String?) {
        let cards = cards.inSwipeOrder()
        let cardIDs = Set(cards.map(\.id))
        var byPlayer: [String: [String: Vote]] = [:]
        for pick in allPicks where cardIDs.contains(pick.cardID) {
            byPlayer[pick.playerID, default: [:]][pick.cardID] = pick.vote
        }
        if let me, byPlayer[me] == nil, players.contains(where: { $0.id == me }) {
            byPlayer[me] = [:]
        }
        let ordered = players.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        let participants = ordered.map(\.id).filter { byPlayer[$0] != nil }

        var groups: [Verdict: [Card]] = [:]
        for verdict in Verdict.allCases { groups[verdict] = [] }
        for card in cards {
            groups[DeckState.classify(card.id, participants: participants, picks: byPlayer), default: []].append(card)
        }

        func vetoedByOther(_ card: Card, _ playerID: String) -> Bool {
            participants.contains { $0 != playerID && byPlayer[$0]?[card.id] == .never }
        }

        var progress: [String: Int] = [:]
        for id in participants {
            progress[id] = cards.filter { byPlayer[id]?[$0.id] != nil }.count
        }

        let queue: [Card]
        if let me, let mine = byPlayer[me] {
            queue = cards.filter { mine[$0.id] == nil && !vetoedByOther($0, me) }
        } else {
            queue = cards
        }

        self.cards = cards
        self.participants = participants
        self.picks = byPlayer
        self.groups = groups
        self.queue = queue
        self.me = me
        self.progress = progress
    }

    public static func classify(_ cardID: String, participants: [String], picks: [String: [String: Vote]]) -> Verdict {
        let cast = participants.compactMap { picks[$0]?[cardID] }
        if cast.contains(.never) { return .trash }
        if participants.isEmpty || cast.count < participants.count { return .pending }
        if cast.allSatisfy({ $0 == .nope }) { return .trash }
        if cast.allSatisfy({ $0 == .love }) { return .perfect }
        if cast.allSatisfy({ $0 == .love || $0 == .like }) { return .match }
        if cast.contains(.love) { return .debate }
        return .split
    }

    public func verdict(for card: Card) -> Verdict {
        DeckState.classify(card.id, participants: participants, picks: picks)
    }

    public func cards(_ verdict: Verdict) -> [Card] {
        groups[verdict] ?? []
    }

    public var matchCount: Int {
        cards(.perfect).count + cards(.match).count
    }

    /// Cards left in your stack that someone else said Nope to. Cards with a
    /// Never don't get this far: they're already out of your stack.
    public var rejectedByOthers: [Card] {
        queue.filter { card in participants.contains { $0 != me && picks[$0]?[card.id] == .nope } }
    }

    /// The same deck with every card someone else rejected taken out of your stack.
    public func skippingRejects() -> DeckState {
        var copy = self
        let out = Set(rejectedByOthers.map(\.id))
        copy.queue = queue.filter { !out.contains($0.id) }
        return copy
    }

    /// Cards a person still has to swipe.
    public func remaining(for playerID: String) -> Int {
        let mine = picks[playerID] ?? [:]
        return cards.filter { card in
            mine[card.id] == nil && !participants.contains { $0 != playerID && picks[$0]?[card.id] == .never }
        }.count
    }

    public func vote(of playerID: String, on cardID: String) -> Vote? {
        picks[playerID]?[cardID]
    }

    /// What the spinner picks from: every card everyone loves or likes.
    public var spinCandidates: [Card] {
        cards(.perfect) + cards(.match)
    }

    /// People who've voted on at least one card.
    public var activeParticipants: [String] {
        participants.filter { (progress[$0] ?? 0) > 0 }
    }
}
