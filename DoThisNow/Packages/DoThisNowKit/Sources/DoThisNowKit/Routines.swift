import Foundation

/// One step of a routine, like "Get ready, 20 min".
public struct ChainStep: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var minutes: Int

    public init(id: String = newID(), title: String, minutes: Int) {
        self.id = id
        self.title = title
        self.minutes = max(1, minutes)
    }

    private enum CodingKeys: String, CodingKey { case id, title, minutes }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
                  minutes: try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 15)
    }
}

/// Tasks linked in a set order (app only), like a morning routine: wake up,
/// get ready, eat, stretch, walk. On a day it's one joined block that moves
/// as a whole, and taking a step out shrinks it.
public struct Routine: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var steps: [ChainStep]

    public init(id: String = newID(), name: String, steps: [ChainStep] = []) {
        self.id = id
        self.name = name
        self.steps = steps
    }

    public var minutes: Int {
        steps.reduce(0) { $0 + $1.minutes }
    }

    private enum CodingKeys: String, CodingKey { case id, name, steps }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  name: try c.decodeIfPresent(String.self, forKey: .name) ?? "",
                  steps: try c.decodeIfPresent([ChainStep].self, forKey: .steps) ?? [])
    }
}

extension Engine {
    /// Ref ids of routine steps on a day start with this, so finishing one
    /// ticks nothing off anywhere else.
    public static let routinePrefix = "routine-"
}

extension PlannerState {
    public func routine(_ id: String) -> Routine? {
        routines.first { $0.id == id }
    }

    public mutating func saveRoutine(_ routine: Routine) {
        var copy = routine
        copy.name = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.steps = routine.steps
            .map { ChainStep(id: $0.id, title: $0.title.trimmingCharacters(in: .whitespacesAndNewlines), minutes: $0.minutes) }
            .filter { !$0.title.isEmpty }
        if let index = routines.firstIndex(where: { $0.id == copy.id }) {
            routines[index] = copy
        } else {
            routines.append(copy)
        }
    }

    public mutating func deleteRoutine(_ id: String) {
        routines.removeAll { $0.id == id }
    }

    /// The blocks of one placed routine, in order.
    public func chain(_ chainID: String) -> [TimeBlock] {
        blocks.filter { $0.chainID == chainID }.sorted { $0.start < $1.start }
    }

    /// Puts a routine on a day as joined blocks, back to back from `start`.
    /// Returns the new chain's id.
    @discardableResult
    public mutating func placeRoutine(_ routineID: String, on day: CalendarDay, at start: Int) -> String? {
        guard let routine = routine(routineID), !routine.steps.isEmpty else { return nil }
        let chainID = newID()
        var cursor = max(0, start)
        for step in routine.steps {
            var block = TimeBlock(ref: SourceRef(.inbox, Engine.routinePrefix + chainID + "-" + step.id), title: step.title,
                                  day: day, start: cursor, minutes: step.minutes)
            block.chainID = chainID
            block.chainName = routine.name
            blocks.append(block)
            cursor += step.minutes
        }
        return chainID
    }

    /// Moves the whole chain a block belongs to so that block starts at
    /// `minute`. The steps stay back to back, in order.
    public mutating func moveChain(of blockID: String, to minute: Int) {
        guard let moved = block(blockID), let chainID = moved.chainID else { return }
        let steps = chain(chainID)
        guard let index = steps.firstIndex(where: { $0.id == blockID }) else { return }
        let before = steps[..<index].reduce(0) { $0 + $1.minutes }
        var cursor = max(0, minute - before)
        for step in steps {
            updateBlock(step.id) { $0.start = cursor }
            cursor += step.minutes
        }
    }

    /// Lays a chain back to back from its first step, after a step moved or
    /// changed length.
    public mutating func closeChain(_ chainID: String) {
        let steps = chain(chainID)
        guard var cursor = steps.first?.start else { return }
        for step in steps {
            updateBlock(step.id) { $0.start = cursor }
            cursor += step.minutes
        }
    }

    /// Takes one step out of a routine on the day; the steps after it slide up.
    public mutating func removeFromChain(_ blockID: String) {
        guard let removed = block(blockID), let chainID = removed.chainID else { return }
        let first = chain(chainID).first?.start ?? removed.start
        blocks.removeAll { $0.id == blockID }
        var cursor = first
        for step in chain(chainID) {
            updateBlock(step.id) { $0.start = cursor }
            cursor += step.minutes
        }
    }

    /// Unlinks a chain: its steps stay on the day as separate blocks.
    public mutating func unlinkChain(_ chainID: String) {
        for step in chain(chainID) {
            updateBlock(step.id) { b in
                b.chainID = nil
                b.chainName = nil
            }
        }
    }

    /// Links blocks on one day into a chain in their time order, back to back
    /// from the first. Returns the chain id.
    @discardableResult
    public mutating func linkBlocks(_ ids: [String], name: String) -> String? {
        let picked = blocks.filter { ids.contains($0.id) && !$0.done }.sorted { $0.start < $1.start }
        guard picked.count >= 2, Set(picked.map(\.day)).count == 1 else { return nil }
        let chainID = newID()
        for block in picked {
            updateBlock(block.id) { b in
                b.chainID = chainID
                b.chainName = name
            }
        }
        closeChain(chainID)
        return chainID
    }
}
