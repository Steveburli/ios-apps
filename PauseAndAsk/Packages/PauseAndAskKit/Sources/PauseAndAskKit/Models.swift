import Foundation

/// A podcast.
public struct Show: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var feedURL: URL
    public var title: String
    public var author: String
    public var artworkURL: URL?
    public var summary: String
    /// The feed's language, like "en-us".
    public var language: String?

    public var id: String { feedURL.absoluteString }

    public init(feedURL: URL, title: String, author: String = "", artworkURL: URL? = nil,
                summary: String = "", language: String? = nil) {
        self.feedURL = feedURL
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.summary = summary
        self.language = language
    }

    enum CodingKeys: String, CodingKey {
        case feedURL, title, author, artworkURL, summary, language
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        feedURL = try c.decode(URL.self, forKey: .feedURL)
        title = c.value(.title, or: "Podcast")
        author = c.value(.author, or: "")
        artworkURL = c.optional(.artworkURL)
        summary = c.value(.summary, or: "")
        language = c.optional(.language)
    }
}

/// A written version of an episode that the feed links to.
public struct TranscriptLink: Codable, Equatable, Hashable, Sendable {
    public var url: URL
    public var type: String

    public init(url: URL, type: String) {
        self.url = url
        self.type = type
    }
}

public struct Episode: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var showID: String
    public var showTitle: String
    public var showAuthor: String
    public var title: String
    public var published: Date?
    /// In seconds, as the feed says. The real length is known once the file is here.
    public var duration: Double?
    public var audioURL: URL
    public var audioType: String?
    public var summary: String
    public var artworkURL: URL?
    public var transcripts: [TranscriptLink]
    /// Hosts and guests the feed names.
    public var people: [String]
    public var language: String?

    public init(id: String, showID: String, showTitle: String, showAuthor: String = "", title: String,
                published: Date? = nil, duration: Double? = nil, audioURL: URL, audioType: String? = nil,
                summary: String = "", artworkURL: URL? = nil, transcripts: [TranscriptLink] = [],
                people: [String] = [], language: String? = nil) {
        self.id = id
        self.showID = showID
        self.showTitle = showTitle
        self.showAuthor = showAuthor
        self.title = title
        self.published = published
        self.duration = duration
        self.audioURL = audioURL
        self.audioType = audioType
        self.summary = summary
        self.artworkURL = artworkURL
        self.transcripts = transcripts
        self.people = people
        self.language = language
    }

    enum CodingKeys: String, CodingKey {
        case id, showID, showTitle, showAuthor, title, published, duration, audioURL, audioType
        case summary, artworkURL, transcripts, people, language
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        audioURL = try c.decode(URL.self, forKey: .audioURL)
        showID = c.value(.showID, or: "")
        showTitle = c.value(.showTitle, or: "")
        showAuthor = c.value(.showAuthor, or: "")
        title = c.value(.title, or: "Episode")
        published = c.optional(.published)
        duration = c.optional(.duration)
        audioType = c.optional(.audioType)
        summary = c.value(.summary, or: "")
        artworkURL = c.optional(.artworkURL)
        transcripts = c.list(.transcripts)
        people = c.list(.people)
        language = c.optional(.language)
    }

    /// The downloaded file's name. The ending matters: iOS uses it to pick a decoder.
    public var fileName: String {
        let known = ["mp3", "m4a", "aac", "mp4", "wav", "aif", "aiff", "caf", "flac"]
        var ending = audioURL.pathExtension.lowercased()
        if !known.contains(ending) {
            switch audioType?.lowercased() ?? "" {
            case let type where type.contains("mp4") || type.contains("m4a"): ending = "m4a"
            case let type where type.contains("aac"): ending = "aac"
            case let type where type.contains("wav"): ending = "wav"
            default: ending = "mp3"
            }
        }
        return StableID.fileSafe(id) + "." + ending
    }
}

/// Something saved at a spot in an episode.
public struct Moment: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case interesting, note, question

        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: raw) ?? .note
        }
    }

    public var id: UUID
    public var episodeID: String
    public var kind: Kind
    /// Seconds into the episode.
    public var time: Double
    public var created: Date
    /// The note or the question. Empty for Interesting.
    public var text: String
    /// The AI's guess, once there is one.
    public var answer: String?

    public init(id: UUID = UUID(), episodeID: String, kind: Kind, time: Double, created: Date = Date(),
                text: String = "", answer: String? = nil) {
        self.id = id
        self.episodeID = episodeID
        self.kind = kind
        self.time = time
        self.created = created
        self.text = text
        self.answer = answer
    }

    enum CodingKeys: String, CodingKey {
        case id, episodeID, kind, time, created, text, answer
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        episodeID = try c.decode(String.self, forKey: .episodeID)
        id = c.value(.id, or: UUID())
        kind = c.value(.kind, or: .note)
        time = c.value(.time, or: 0)
        created = c.value(.created, or: Date(timeIntervalSince1970: 0))
        text = c.value(.text, or: "")
        answer = c.optional(.answer)
    }

    /// People tap a moment after the good part starts, so going back starts a little earlier.
    public static let leadIn: Double = 10

    public var replayTime: Double { max(0, time - Moment.leadIn) }
}
