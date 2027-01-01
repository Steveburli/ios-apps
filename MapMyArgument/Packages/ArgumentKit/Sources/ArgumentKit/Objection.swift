import Foundation

private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

/// What someone who rated a map said against one of its claims, the same way as `objections` in
/// web/js/engine.js. They're kept as counters in the rating.
public struct Objection: Equatable, Sendable {
    public let claim: String
    public let text: String
    /// The owner's claim already has this counter-argument.
    public let known: Bool

    /// In the map's order. A map built separately isn't a rating, so its counters aren't objections to this one.
    public static func list(owner: ArgumentMap, rating: ArgumentMap) -> [Objection] {
        guard !rating.basedOn.isEmpty, rating.basedOn == owner.id else { return [] }
        return owner.claims.flatMap { c -> [Objection] in
            let have = Set(c.counters.map { trimmed($0.text).lowercased() })
            let said = rating.claims.first { $0.id == c.id }?.counters ?? []
            return said.map { trimmed($0.text) }.filter { !$0.isEmpty }
                .map { Objection(claim: c.id, text: $0, known: have.contains($0.lowercased())) }
        }
    }
}

/// A common way an argument goes wrong, to start an objection with (`Catalog.fallacies`).
public struct Fallacy: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let text: String

    var starter: String { label + ": " + text }

    /// Which fallacy an objection starts with, if any.
    public static func starting(_ objection: String) -> Fallacy? {
        let text = trimmed(objection)
        return Catalog.fallacies.first { text.hasPrefix($0.starter) }
    }

    /// Starts an objection with this fallacy, swaps the one it starts with, or takes it off again.
    /// What they typed stays.
    public func toggled(in objection: String) -> String {
        let had = Fallacy.starting(objection)
        var rest = String(objection.drop { $0.isWhitespace })
        if let had { rest = String(rest.dropFirst(had.starter.count).drop { $0.isWhitespace }) }
        return had == self ? rest : starter + " " + rest
    }
}
