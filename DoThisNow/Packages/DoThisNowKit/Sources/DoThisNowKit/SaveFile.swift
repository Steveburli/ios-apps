import Foundation

/// A saved file that is never written over while what's in it couldn't be read.
///
/// The app used to start empty when its file didn't open, and the next tap
/// saved that empty list over everything. Now a file that won't open is moved
/// aside under its own name and kept, the last good backup is used instead,
/// and nothing is saved until one of those has happened.
public struct SaveFile<Value: Codable> {
    public enum Outcome {
        /// Nothing has been saved yet.
        case empty
        case loaded(Value)
        /// The file wouldn't open (it's kept aside), so this is the backup.
        case restored(Value)
        /// The file wouldn't open and there's no usable backup. The file is kept aside.
        case damaged
        /// The file is there but can't be read right now, for example because
        /// the iPhone restarted and hasn't been unlocked. Nothing was touched
        /// and nothing will be saved: load again later.
        case unavailable
    }

    public enum SaveError: Error {
        /// The file hasn't been read yet, so writing could lose what's in it.
        case notLoaded
    }

    public let url: URL
    public let backupURL: URL
    /// Saving is allowed only after the file was read, or set aside.
    public private(set) var canSave = false
    /// The least time between two backups while the app keeps saving.
    let backupEvery: TimeInterval
    private var lastBackup: Date?

    public init(url: URL, backupEvery: TimeInterval = 600) {
        self.url = url
        self.backupEvery = backupEvery
        backupURL = url.deletingPathExtension().appendingPathExtension("backup.json")
    }

    /// Reads the file. `giveUp` false leaves a file that can't be read at all
    /// alone, to try again later; true treats it like a damaged one. A file
    /// that reads but makes no sense is always damaged.
    public mutating func load(giveUp: Bool, now: Date = Date()) -> Outcome {
        canSave = false
        var foundDamage = false
        if FileManager.default.fileExists(atPath: url.path) {
            switch Self.read(url) {
            case .value(let value, let data):
                canSave = true
                writeBackup(data, now: now)
                return .loaded(value)
            case .unreadable where !giveUp:
                return .unavailable
            case .unreadable, .nonsense:
                guard setAside(url, now: now) else { return .unavailable }
                foundDamage = true
            }
        }
        if FileManager.default.fileExists(atPath: backupURL.path) {
            switch Self.read(backupURL) {
            case .value(let value, _):
                canSave = true
                return .restored(value)
            case .unreadable where !giveUp:
                return .unavailable
            case .unreadable, .nonsense:
                guard setAside(backupURL, now: now) else { return .unavailable }
                foundDamage = true
            }
        }
        canSave = true
        return foundDamage ? .damaged : .empty
    }

    /// Writes the file, and now and then the backup too.
    public mutating func save(_ value: Value, now: Date = Date()) throws {
        guard canSave else { throw SaveError.notLoaded }
        let data = try JSONEncoder().encode(value)
        try data.write(to: url, options: .atomic)
        if let lastBackup, abs(now.timeIntervalSince(lastBackup)) < backupEvery { return }
        // Only something that opens again is worth keeping as the backup.
        if (try? JSONDecoder().decode(Value.self, from: data)) != nil {
            writeBackup(data, now: now)
        }
    }

    /// Deletes the backup and every file kept aside, for "Erase everything".
    public mutating func deleteCopies() {
        try? FileManager.default.removeItem(at: backupURL)
        for copy in keptAside { try? FileManager.default.removeItem(at: copy) }
        lastBackup = nil
    }

    /// The files that wouldn't open, kept next to the saved one.
    public var keptAside: [URL] {
        let folder = url.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(asidePrefix) }.sorted().map { folder.appendingPathComponent($0) }
    }

    private var asidePrefix: String {
        url.deletingPathExtension().lastPathComponent + ".unreadable-"
    }

    private enum Contents {
        case value(Value, Data)
        case unreadable
        case nonsense
    }

    private static func read(_ url: URL) -> Contents {
        guard let data = try? Data(contentsOf: url) else { return .unreadable }
        guard let value = try? JSONDecoder().decode(Value.self, from: data) else { return .nonsense }
        return .value(value, data)
    }

    private mutating func writeBackup(_ data: Data, now: Date) {
        if (try? data.write(to: backupURL, options: .atomic)) != nil { lastBackup = now }
    }

    /// Moves a file out of the way without ever replacing an earlier one.
    private func setAside(_ file: URL, now: Date) -> Bool {
        let folder = url.deletingLastPathComponent()
        let stamp = Int(now.timeIntervalSince1970)
        for number in 0..<100 {
            let copy = folder.appendingPathComponent("\(asidePrefix)\(stamp)-\(number).json")
            if FileManager.default.fileExists(atPath: copy.path) { continue }
            return (try? FileManager.default.moveItem(at: file, to: copy)) != nil
        }
        return false
    }
}
