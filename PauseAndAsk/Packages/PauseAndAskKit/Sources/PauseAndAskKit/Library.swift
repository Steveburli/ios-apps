import Foundation

/// An opened episode and the place reached in it.
public struct SavedEpisode: Codable, Equatable, Sendable {
    public var episode: Episode
    public var position: Double
    /// The file's real length, once known.
    public var length: Double?
    /// Nil when it's only kept because a moment points at it.
    public var lastPlayed: Date?
    public var finished: Bool

    public init(episode: Episode, position: Double = 0, length: Double? = nil, lastPlayed: Date? = nil,
                finished: Bool = false) {
        self.episode = episode
        self.position = position
        self.length = length
        self.lastPlayed = lastPlayed
        self.finished = finished
    }

    enum CodingKeys: String, CodingKey {
        case episode, position, length, lastPlayed, finished
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        episode = try c.decode(Episode.self, forKey: .episode)
        position = c.value(.position, or: 0)
        length = c.optional(.length)
        lastPlayed = c.optional(.lastPlayed)
        finished = c.value(.finished, or: false)
    }

    public var totalLength: Double? { length ?? episode.duration }

    /// 0 to 1, or nil when the length isn't known.
    public var progress: Double? {
        guard let total = totalLength, total > 0 else { return nil }
        return min(1, max(0, position / total))
    }
}

/// Everything the app remembers: the one saved file.
public struct Library: Codable, Equatable, Sendable {
    /// Opened shows, newest first.
    public var shows: [Show]
    public var episodes: [SavedEpisode]
    public var moments: [Moment]

    public init(shows: [Show] = [], episodes: [SavedEpisode] = [], moments: [Moment] = []) {
        self.shows = shows
        self.episodes = episodes
        self.moments = moments
    }

    enum CodingKeys: String, CodingKey {
        case shows, episodes, moments
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shows = c.list(.shows)
        episodes = c.list(.episodes)
        moments = c.list(.moments)
    }

    // MARK: - Shows

    public static let recentShowLimit = 30

    /// Puts a show at the front of the recent list.
    public mutating func opened(_ show: Show) {
        shows.removeAll { $0.id == show.id }
        shows.insert(show, at: 0)
        if shows.count > Library.recentShowLimit {
            shows.removeLast(shows.count - Library.recentShowLimit)
        }
    }

    public mutating func removeShow(_ id: String) {
        shows.removeAll { $0.id == id }
    }

    // MARK: - Episodes

    public func saved(_ episodeID: String) -> SavedEpisode? {
        episodes.first { $0.episode.id == episodeID }
    }

    /// Remembers that an episode was picked. Its place is kept.
    public mutating func played(_ episode: Episode, at date: Date) {
        if let index = index(of: episode.id) {
            episodes[index].episode = episode
            episodes[index].lastPlayed = date
        } else {
            episodes.append(SavedEpisode(episode: episode, lastPlayed: date))
        }
    }

    /// How close to the end counts as finished.
    public static let finishMargin: Double = 20

    public mutating func setPosition(_ position: Double, length: Double?, for episodeID: String) {
        guard let index = index(of: episodeID), position.isFinite else { return }
        if let length, length.isFinite, length > 0 { episodes[index].length = length }
        let total = episodes[index].length ?? 0
        if total > Library.finishMargin * 2, position >= total - Library.finishMargin {
            episodes[index].finished = true
            episodes[index].position = 0
        } else {
            episodes[index].position = max(0, position)
            if position > 1 { episodes[index].finished = false }
        }
    }

    /// Newest first.
    public var recentEpisodes: [SavedEpisode] {
        episodes
            .filter { $0.lastPlayed != nil }
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
    }

    /// Takes an episode off the recent list. It stays on file while a moment points at it.
    public mutating func removeFromRecent(_ episodeID: String) {
        guard let index = index(of: episodeID) else { return }
        episodes[index].lastPlayed = nil
        dropUnused()
    }

    private func index(of episodeID: String) -> Int? {
        episodes.firstIndex { $0.episode.id == episodeID }
    }

    private mutating func dropUnused() {
        let needed = Set(moments.map(\.episodeID))
        episodes.removeAll { $0.lastPlayed == nil && !needed.contains($0.episode.id) }
    }

    // MARK: - Moments

    public mutating func add(_ moment: Moment) {
        moments.append(moment)
    }

    public mutating func removeMoment(_ id: UUID) {
        moments.removeAll { $0.id == id }
        dropUnused()
    }

    public mutating func updateMoment(_ id: UUID, _ change: (inout Moment) -> Void) {
        guard let index = moments.firstIndex(where: { $0.id == id }) else { return }
        change(&moments[index])
    }

    /// In the order they come up in the episode.
    public func moments(in episodeID: String) -> [Moment] {
        moments.filter { $0.episodeID == episodeID }.sorted { ($0.time, $0.created) < ($1.time, $1.created) }
    }

    public struct MomentGroup: Equatable, Identifiable, Sendable {
        public var episode: Episode
        public var moments: [Moment]

        public var id: String { episode.id }
    }

    /// Moments by episode. The episode with the newest moment comes first.
    public func momentGroups(kind: Moment.Kind? = nil) -> [MomentGroup] {
        let wanted = moments.filter { kind == nil || $0.kind == kind }
        let byEpisode = Dictionary(grouping: wanted, by: \.episodeID)
        let groups: [(group: MomentGroup, newest: Date)] = byEpisode.compactMap { id, found in
            guard let episode = saved(id)?.episode else { return nil }
            let ordered = found.sorted { ($0.time, $0.created) < ($1.time, $1.created) }
            return (MomentGroup(episode: episode, moments: ordered), found.map(\.created).max() ?? .distantPast)
        }
        return groups.sorted { $0.newest > $1.newest }.map(\.group)
    }
}

/// Reads and writes `library.json`. A file that can't be understood is set aside, never
/// written over.
public struct LibraryStore: Sendable {
    public struct Loaded: Sendable {
        public var library: Library
        /// Set when the old file couldn't be used.
        public var setAside: URL?
    }

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public var fileURL: URL { folder.appendingPathComponent("library.json") }

    /// Throws only when the file is there but iOS won't let us read it. Don't save after that.
    public func load(now: Date = Date()) throws -> Loaded {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return Loaded(library: Library()) }
        let data = try Data(contentsOf: fileURL)
        if let library = try? JSONDecoder().decode(Library.self, from: data) {
            return Loaded(library: library)
        }
        let aside = folder.appendingPathComponent("library-damaged-\(Int(now.timeIntervalSince1970)).json")
        try FileManager.default.moveItem(at: fileURL, to: aside)
        return Loaded(library: Library(), setAside: aside)
    }

    public func save(_ library: Library) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: fileURL, options: .atomic)
    }
}
