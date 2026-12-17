import Foundation

/// One line of a pasted note, ready for the import preview.
public struct NoteLine: Identifiable, Equatable, Sendable {
    /// Its place in the note.
    public let id: Int
    /// The words, with any bullet, number or checkbox taken off.
    public let text: String
    /// 0 for a top-level line, 1 or more for indented bullets.
    public let depth: Int
    /// Ends with a colon, like "Groceries:". Left out of the import to start.
    public let looksLikeHeading: Bool

    public init(id: Int, text: String, depth: Int = 0, looksLikeHeading: Bool = false) {
        self.id = id
        self.text = text
        self.depth = depth
        self.looksLikeHeading = looksLikeHeading
    }

    public var key: String { Estimator.key(text) }
}

/// Turns a note (from Apple Notes, a text, anywhere) into lines. Every line
/// or bullet is its own task.
public enum NoteParser {
    private static let bulletPrefixes = ["- [ ]", "- [x]", "- [X]", "* [ ]", "☐", "☑", "✓", "✔", "•", "◦", "▪", "‣", "–", "—", "-", "*", "+"]

    public static func lines(_ text: String) -> [NoteLine] {
        var result: [NoteLine] = []
        for raw in text.components(separatedBy: .newlines) {
            let leading = raw.prefix { $0 == " " || $0 == "\t" }
            let depth = leading.reduce(0) { $0 + ($1 == "\t" ? 1 : 0) } + leading.filter { $0 == " " }.count / 2
            let cleaned = clean(String(raw.dropFirst(leading.count)))
            guard !cleaned.isEmpty else { continue }
            let heading = cleaned.hasSuffix(":")
            let words = heading ? String(cleaned.dropLast()).trimmingCharacters(in: .whitespaces) : cleaned
            guard !words.isEmpty else { continue }
            result.append(NoteLine(id: result.count, text: String(words.prefix(200)), depth: depth, looksLikeHeading: heading))
        }
        return result
    }

    /// Takes off bullets ("- ", "• ", "☐ "), checkboxes and numbers ("1. ", "2) ").
    static func clean(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespaces)
        var changed = true
        while changed {
            changed = false
            for prefix in bulletPrefixes where s.hasPrefix(prefix) {
                let rest = s.dropFirst(prefix.count)
                // "-" and "*" only count as bullets when a space follows, so "-5 degrees" stays.
                if prefix.count == 1 && "-*+".contains(prefix) && !(rest.first?.isWhitespace ?? false) { continue }
                s = String(rest).trimmingCharacters(in: .whitespaces)
                changed = true
                break
            }
        }
        // "1. Call mom" or "2) Pay rent"
        let digits = s.prefix { $0.isNumber }
        if !digits.isEmpty, digits.count <= 3 {
            let rest = s.dropFirst(digits.count)
            if let mark = rest.first, mark == "." || mark == ")", rest.dropFirst().first?.isWhitespace ?? false {
                s = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
        }
        return s
    }
}

/// A note you imported, so pasting it again updates instead of duplicating.
public struct NoteSource: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    /// Shown as a tag on its tasks, like "From my wife".
    public var label: String
    /// Line key → the task it made.
    public var lines: [String: String] = [:]
    public var importedAt: Date
    /// When the "This note may have changed" card was last put off.
    public var nudgedAt: Date?

    public init(id: String = newID(), label: String, importedAt: Date) {
        self.id = id
        self.label = label
        self.importedAt = importedAt
    }

    private enum CodingKeys: String, CodingKey { case id, label, lines, importedAt, nudgedAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  label: try c.decodeIfPresent(String.self, forKey: .label) ?? "",
                  importedAt: try c.decodeIfPresent(Date.self, forKey: .importedAt) ?? Date())
        lines = try c.decodeIfPresent([String: String].self, forKey: .lines) ?? [:]
        nudgedAt = try c.decodeIfPresent(Date.self, forKey: .nudgedAt)
    }
}

/// What pasting a note would do, for the preview.
public struct NoteImportPlan: Equatable, Sendable {
    /// Lines that would become new tasks.
    public var new: [NoteLine] = []
    /// Lines already imported, with the task they made.
    public var kept: [NoteLine] = []
    /// Open tasks from an earlier paste whose line is gone from the note.
    public var gone: [TaskItem] = []
}

extension PlannerState {
    /// Days before the "This note may have changed" card shows.
    public static let noteNudgeDays = 3.0

    public func noteSource(_ id: String?) -> NoteSource? {
        guard let id else { return nil }
        return noteSources.first { $0.id == id }
    }

    /// Splits pasted lines into new, already there, and gone, against an
    /// earlier paste of the same note.
    public func planNoteImport(_ lines: [NoteLine], into sourceID: String?) -> NoteImportPlan {
        var plan = NoteImportPlan()
        let source = noteSource(sourceID)
        var seen: Set<String> = []
        for line in lines {
            let key = line.key
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            if let taskID = source?.lines[key], self.task(taskID)?.isActive ?? false {
                plan.kept.append(line)
            } else {
                plan.new.append(line)
            }
        }
        if let source {
            plan.gone = source.lines
                .filter { !seen.contains($0.key) }
                .compactMap { self.task($0.value) }
                .filter(\.isActive)
                .sorted { $0.created < $1.created }
        }
        return plan
    }

    /// Imports the lines you kept in the preview. New lines become tasks with
    /// the label; lines already there keep their task (its title follows the
    /// note's wording); tasks in `finish` are marked done. Returns the note's id.
    @discardableResult
    public mutating func applyNoteImport(_ lines: [NoteLine], into sourceID: String?, label: String,
                                         finish: [String], at now: Date) -> String {
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        var source = noteSource(sourceID) ?? NoteSource(label: name, importedAt: now)
        source.label = name
        source.importedAt = now
        source.nudgedAt = nil
        for line in lines {
            let key = line.key
            guard !key.isEmpty else { continue }
            if let taskID = source.lines[key], self.task(taskID)?.isActive ?? false {
                updateTask(taskID) { t in
                    t.title = line.text
                    t.label = name.isEmpty ? nil : name
                }
                continue
            }
            var made = TaskItem(title: line.text, created: now)
            made.estimate = estimate(title: line.text).minutes
            made.label = name.isEmpty ? nil : name
            tasks.append(made)
            source.lines[key] = made.id
        }
        for id in finish {
            updateTask(id) { t in
                t.done = true
                t.doneAt = now
            }
            source.lines = source.lines.filter { $0.value != id }
        }
        // Lines whose task is gone or finished elsewhere stop being tracked.
        source.lines = source.lines.filter { self.task($0.value)?.isActive ?? false }
        if let index = noteSources.firstIndex(where: { $0.id == source.id }) {
            noteSources[index] = source
        } else {
            noteSources.append(source)
        }
        return source.id
    }

    /// The first imported note that may have changed since it was pasted.
    public func noteDue(now: Date) -> NoteSource? {
        noteSources.first { source in
            !source.lines.isEmpty
                && now.timeIntervalSince(source.nudgedAt ?? source.importedAt) >= Self.noteNudgeDays * 86_400
        }
    }

    public mutating func putOffNoteNudge(_ id: String, at now: Date) {
        if let index = noteSources.firstIndex(where: { $0.id == id }) {
            noteSources[index].nudgedAt = now
        }
    }

    public mutating func forgetNote(_ id: String) {
        noteSources.removeAll { $0.id == id }
    }
}
