import Foundation

/// Undo and redo for any value, by keeping copies of it from before each change.
///
/// Changes that share a key and come close together (typing in one block, say) count as
/// one step, so Undo takes back a run of typing rather than one letter.
public struct History<Value> {
    public private(set) var undoStack: [Value] = []
    public private(set) var redoStack: [Value] = []
    /// The most steps kept; the oldest are dropped first.
    public var limit: Int
    /// How long after a keyed change another change with the same key still joins it.
    public var joinWindow: TimeInterval

    private var lastKey: String?
    private var lastTime: Date?

    public init(limit: Int = 100, joinWindow: TimeInterval = 1.5) {
        self.limit = limit
        self.joinWindow = joinWindow
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Call before changing the value, with the value as it is now.
    public mutating func record(_ before: Value, key: String? = nil, now: Date = Date()) {
        redoStack.removeAll()
        if let key, key == lastKey, let last = lastTime, now.timeIntervalSince(last) < joinWindow {
            lastTime = now
            return
        }
        undoStack.append(before)
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
        lastKey = key
        lastTime = now
    }

    /// Returns the value to go back to, or nil if there's nothing to undo.
    public mutating func undo(_ current: Value) -> Value? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        lastKey = nil
        return previous
    }

    /// Returns the value to go forward to, or nil if there's nothing to redo.
    public mutating func redo(_ current: Value) -> Value? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        lastKey = nil
        return next
    }

    /// Makes the next change its own step even if it has the same key.
    public mutating func endGroup() {
        lastKey = nil
    }
}

extension History: Sendable where Value: Sendable {}
