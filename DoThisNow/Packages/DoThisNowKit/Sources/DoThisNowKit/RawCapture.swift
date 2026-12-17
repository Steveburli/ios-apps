import Foundation

/// A task jotted down in a few seconds (quick capture or Siri), with no
/// list, priority or time yet. It waits in "Needs details" and never
/// reaches the Now tab until you confirm it.
public struct RawTask: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var text: String
    public var created: Date
    /// "app" or "siri".
    public var via: String

    public init(id: String = newID(), text: String, created: Date, via: String = "app") {
        self.id = id
        self.text = text
        self.created = created
        self.via = via
    }

    private enum CodingKeys: String, CodingKey { case id, text, created, via }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  text: try c.decodeIfPresent(String.self, forKey: .text) ?? "",
                  created: try c.decodeIfPresent(Date.self, forKey: .created) ?? Date(),
                  via: try c.decodeIfPresent(String.self, forKey: .via) ?? "app")
    }
}

/// The app's first guess for a raw task, shown for you to confirm.
public struct RawGuess: Equatable, Sendable {
    public let minutes: Int
    /// "average of 4 timings", "a guess".
    public let minutesWhy: String
    public let tier: Int
    /// "like “Do the dishes” before", "Medium to start".
    public let tierWhy: String
}

extension PlannerState {
    /// Saves the raw words. Nothing else is asked.
    @discardableResult
    public mutating func captureRaw(_ text: String, at now: Date, via: String = "app") -> RawTask? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let raw = RawTask(text: String(trimmed.prefix(300)), created: now, via: via)
        rawTasks.append(raw)
        return raw
    }

    /// Time from your Track history (else a word guess), and the priority
    /// you gave the most similar task before.
    public func guess(for text: String) -> RawGuess {
        let estimate = self.estimate(title: text)
        let match = similarTask(to: text)
        if let match {
            return RawGuess(minutes: estimate.minutes, minutesWhy: estimate.detail,
                            tier: match.tier, tierWhy: "like “\(match.title)” before")
        }
        return RawGuess(minutes: estimate.minutes, minutesWhy: estimate.detail, tier: 3, tierWhy: "Medium to start")
    }

    /// The task, open or finished, most like `text`: the same words first,
    /// else the one sharing the most words (at least half of the shorter
    /// title's), newest first on a tie. Someday tasks never count.
    public func similarTask(to text: String) -> TaskItem? {
        let key = Estimator.key(text)
        guard !key.isEmpty else { return nil }
        let pool = tasks.filter { $0.tier < 4 && !$0.isExample }.sorted { $0.created > $1.created }
        if let same = pool.first(where: { Estimator.key($0.title) == key }) { return same }
        let words = Set(key.split(separator: " ").map(String.init).filter { $0.count >= 3 })
        guard !words.isEmpty else { return nil }
        var best: (task: TaskItem, score: Int)?
        for candidate in pool {
            let theirs = Set(Estimator.key(candidate.title).split(separator: " ").map(String.init).filter { $0.count >= 3 })
            guard !theirs.isEmpty else { continue }
            let shared = words.intersection(theirs).count
            let needed = max(1, (min(words.count, theirs.count) + 1) / 2)
            if shared >= needed, shared > (best?.score ?? 0) { best = (candidate, shared) }
        }
        return best?.task
    }

    /// Turns a raw task into a real one with the details you confirmed.
    @discardableResult
    public mutating func confirmRaw(_ id: String, title: String, minutes: Int, tier: Int, at now: Date) -> TaskItem? {
        guard let index = rawTasks.firstIndex(where: { $0.id == id }) else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? rawTasks[index].text : trimmed
        var made = TaskItem(title: name, created: now)
        made.tier = min(4, max(1, tier))
        made.estimate = max(5, minutes)
        rawTasks.remove(at: index)
        tasks.append(made)
        return made
    }

    public mutating func letGoRaw(_ id: String) {
        rawTasks.removeAll { $0.id == id }
    }
}
