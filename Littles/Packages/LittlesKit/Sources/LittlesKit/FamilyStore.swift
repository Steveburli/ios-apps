import Foundation

/// Reads and writes `family.json`, and makes sure a file that can't be read is
/// never saved over. A damaged file is set aside, not deleted, and a copy from
/// each of the last seven days the app was used is kept in `backups/`.
public struct FamilyStore {
    public enum Loaded {
        /// The saved family.
        case ready(FamilyState)
        /// Nothing has been saved yet.
        case firstLaunch
        /// The saved file was damaged or missing, so this is the newest daily copy that reads.
        case restored(FamilyState, day: String)
        /// The saved file was damaged and there was no daily copy to go back to.
        case startedOver
        /// The file is there but can't be opened now (the phone hasn't been
        /// unlocked since it restarted). Nothing may be saved until it can be.
        case locked
    }

    public static let backupsToKeep = 7

    public let folder: URL
    private let options: Data.WritingOptions
    private let calendar: Calendar
    private var files: FileManager { .default }

    public init(folder: URL, options: Data.WritingOptions = .atomic, calendar: Calendar = Dates.calendar) {
        self.folder = folder
        self.options = options
        self.calendar = calendar
    }

    public var fileURL: URL { folder.appendingPathComponent("family.json") }
    public var backupsFolder: URL { folder.appendingPathComponent("backups", isDirectory: true) }

    // MARK: Load and save

    public func load(now: Date = Date()) -> Loaded {
        guard files.fileExists(atPath: fileURL.path) else { return restore() ?? .firstLaunch }
        guard let data = try? Data(contentsOf: fileURL) else { return .locked }
        if let state = Self.decode(data) {
            backUp(now: now)
            return .ready(state)
        }
        // If the damaged file can't be moved out of the way, don't let anything save over it.
        guard setAside(now: now) else { return .locked }
        return restore() ?? .startedOver
    }

    /// Saves the family. The first save of a day keeps a copy of the file as it was before.
    public func save(_ state: FamilyState, now: Date = Date()) throws {
        let data = try JSONEncoder().encode(state)
        backUp(now: now)
        try data.write(to: fileURL, options: options)
    }

    private static func decode(_ data: Data) -> FamilyState? {
        try? JSONDecoder().decode(FamilyState.self, from: data)
    }

    // MARK: Daily copies

    /// The days with a copy, oldest first.
    public var backupDays: [String] {
        let names = (try? files.contentsOfDirectory(atPath: backupsFolder.path)) ?? []
        return names.filter { $0.hasPrefix("family-") && $0.hasSuffix(".json") }
            .map { String($0.dropFirst("family-".count).dropLast(".json".count)) }
            .sorted()
    }

    private func backupURL(_ day: String) -> URL {
        backupsFolder.appendingPathComponent("family-\(day).json")
    }

    private func backUp(now: Date) {
        let copy = backupURL(Dates.key(now, calendar: calendar))
        guard !files.fileExists(atPath: copy.path), let data = try? Data(contentsOf: fileURL) else { return }
        try? files.createDirectory(at: backupsFolder, withIntermediateDirectories: true)
        guard (try? data.write(to: copy, options: options)) != nil else { return }
        for day in backupDays.dropLast(Self.backupsToKeep) {
            try? files.removeItem(at: backupURL(day))
        }
    }

    private func restore() -> Loaded? {
        for day in backupDays.reversed() {
            if let data = try? Data(contentsOf: backupURL(day)), let state = Self.decode(data) {
                try? data.write(to: fileURL, options: options)
                return .restored(state, day: day)
            }
        }
        return nil
    }

    // MARK: Damaged files

    /// Damaged files that were set aside, oldest first.
    public var damagedFiles: [URL] {
        let names = (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix("family-unreadable-") }.sorted().map { folder.appendingPathComponent($0) }
    }

    private func setAside(now: Date) -> Bool {
        let name = "family-unreadable-\(Dates.key(now, calendar: calendar))-\(Int(now.timeIntervalSince1970)).json"
        return (try? files.moveItem(at: fileURL, to: folder.appendingPathComponent(name))) != nil
    }
}
