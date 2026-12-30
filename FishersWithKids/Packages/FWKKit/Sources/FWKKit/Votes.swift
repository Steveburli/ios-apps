import Foundation

/// The four swipes, with the same names and saved values as Mutual.
public enum Vote: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Swipe up.
    case love = "super"
    /// Swipe right.
    case like
    /// Swipe left.
    case nope
    /// Swipe down. Hides the place on this phone until it's restored.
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

    public var keeps: Bool { self == .love || self == .like }
}

/// The two parents' votes in one deck. Round 1 is whoever built the deck;
/// round 2 is the spouse, on the shortlist only.
public struct Ballot: Equatable, Sendable {
    public var cards: [String]
    public var first: [String: Vote] = [:]
    public var second: [String: Vote] = [:]

    public init(cards: [String]) {
        self.cards = cards
    }

    /// Round 1's Likes and Loves, in deck order.
    public var shortlist: [String] {
        cards.filter { first[$0]?.keeps == true }
    }

    public var firstQueue: [String] { cards.filter { first[$0] == nil } }
    public var secondQueue: [String] { shortlist.filter { second[$0] == nil } }
}

/// Where a place lands after both rounds. Ported from Mutual's results logic,
/// with "All like it" split by who loved it.
public enum Tier: String, CaseIterable, Sendable {
    case bothLoved, lovedAndLiked, bothLiked

    public var title: String {
        switch self {
        case .bothLoved: return "Both loved"
        case .lovedAndLiked: return "One loved, one liked"
        case .bothLiked: return "Both liked"
        }
    }
}

public struct Outcome: Equatable, Sendable {
    public let title: String
    public let note: String
    public let ids: [String]
}

public enum Results {
    public static func tier(_ a: Vote?, _ b: Vote?) -> Tier? {
        guard let a, let b, a.keeps, b.keeps else { return nil }
        if a == .love && b == .love { return .bothLoved }
        if a == .love || b == .love { return .lovedAndLiked }
        return .bothLiked
    }

    /// What the results screen shows: places both loved; if none, loved+liked
    /// then both liked. An empty list means nothing matched.
    public static func both(_ ballot: Ballot) -> [Outcome] {
        var byTier: [Tier: [String]] = [:]
        for id in ballot.shortlist {
            if let tier = tier(ballot.first[id], ballot.second[id]) { byTier[tier, default: []].append(id) }
        }
        if let loved = byTier[.bothLoved] {
            return [Outcome(title: Tier.bothLoved.title, note: "Unanimous. Start here.", ids: loved)]
        }
        return [Tier.lovedAndLiked, .bothLiked].compactMap { tier in
            byTier[tier].map {
                Outcome(title: tier.title, note: "Nothing you both loved, so these are the next best.", ids: $0)
            }
        }
    }

    /// "Just me today": your Loves, or your Likes when you loved nothing.
    public static func solo(_ ballot: Ballot) -> [Outcome] {
        let loved = ballot.cards.filter { ballot.first[$0] == .love }
        let liked = ballot.cards.filter { ballot.first[$0] == .like }
        var out: [Outcome] = []
        if !loved.isEmpty { out.append(Outcome(title: "You loved", note: "Start here.", ids: loved)) }
        if !liked.isEmpty { out.append(Outcome(title: "You liked", note: "Also good.", ids: liked)) }
        return out
    }
}
