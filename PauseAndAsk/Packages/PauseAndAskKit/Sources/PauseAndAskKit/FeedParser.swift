import Foundation

public struct Feed: Equatable, Sendable {
    public var show: Show
    /// In the feed's order, which is nearly always newest first.
    public var episodes: [Episode]

    public init(show: Show, episodes: [Episode]) {
        self.show = show
        self.episodes = episodes
    }
}

public enum FeedError: Error, Equatable {
    /// Not a podcast feed, or one with nothing to play.
    case nothingToPlay
}

/// Reads a podcast's RSS feed.
public enum FeedParser {
    public static let episodeLimit = 1000

    /// `known` fills in what the feed leaves out. The feed address always stays the same, because
    /// saved episodes are filed under it.
    public static func parse(_ data: Data, known: Show) throws -> Feed {
        let reader = Reader(known: known)
        let parser = XMLParser(data: data)
        parser.delegate = reader
        // A feed with a mistake partway down still gives the episodes above it.
        parser.parse()
        guard !reader.episodes.isEmpty else { throw FeedError.nothingToPlay }
        var show = reader.show
        if show.artworkURL == nil { show.artworkURL = known.artworkURL }
        // The channel's own details can come after its episodes, so finish those now.
        let episodes = reader.episodes.map { episode -> Episode in
            var episode = episode
            episode.showTitle = show.title
            episode.showAuthor = show.author
            episode.language = show.language
            if episode.artworkURL == nil { episode.artworkURL = show.artworkURL }
            return episode
        }
        return Feed(show: show, episodes: episodes)
    }

    static func date(_ text: String) -> Date? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The weekday is optional and sometimes wrong, which would fail the whole date.
        if let comma = text.firstIndex(of: ",") {
            text = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
        }
        for formatter in formatters {
            if let date = formatter.date(from: text) { return date }
        }
        return ISO8601DateFormatter().date(from: text)
    }

    private static let formatters: [DateFormatter] = [
        "d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss zzz", "d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm zzz",
        "d MMMM yyyy HH:mm:ss Z", "d MMM yyyy",
    ].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = format
        return formatter
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var show: Show
        var episodes: [Episode] = []

        private struct Item {
            var title = ""
            var guid = ""
            var date = ""
            var duration = ""
            var texts: [String: String] = [:]
            var artwork: URL?
            var audio: URL?
            var audioType: String?
            var transcripts: [TranscriptLink] = []
            var people: [String] = []
        }

        private let known: Show
        private var item: Item?
        private var path: [String] = []
        private var text = ""
        private var ids = Set<String>()
        private var hasShowImage = false

        init(known: Show) {
            self.known = known
            show = known
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            path.append(name)
            text = ""
            switch name {
            case "item":
                item = Item()
            case "enclosure" where item?.audio == nil:
                let type = attributes["type"]?.lowercased()
                guard type?.hasPrefix("video") != true, type?.hasPrefix("image") != true else { break }
                item?.audio = Self.url(attributes["url"])
                item?.audioType = type
            case "itunes:image":
                guard let url = Self.url(attributes["href"]) else { break }
                if item != nil {
                    item?.artwork = url
                } else {
                    show.artworkURL = url
                    hasShowImage = true
                }
            case "podcast:transcript":
                if let url = Self.url(attributes["url"]) {
                    item?.transcripts.append(TranscriptLink(url: url, type: attributes["type"]?.lowercased() ?? ""))
                }
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(_ parser: XMLParser, foundCDATA data: Data) {
            text += String(decoding: data, as: UTF8.self)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            text = ""
            if !path.isEmpty { path.removeLast() }
            let parent = path.last

            if name == "item" {
                finishItem(parser)
                return
            }
            guard !value.isEmpty else { return }
            if parent == "item" {
                switch name {
                case "title": item?.title = PlainText.fromHTML(value)
                case "itunes:title" where item?.title.isEmpty == true: item?.title = PlainText.fromHTML(value)
                case "guid": item?.guid = value
                case "pubDate": item?.date = value
                case "itunes:duration": item?.duration = value
                case "description", "itunes:summary", "content:encoded": item?.texts[name] = value
                case "podcast:person":
                    if item?.people.contains(value) == false { item?.people.append(value) }
                default: break
                }
            } else if parent == "channel" {
                switch name {
                case "title": show.title = PlainText.fromHTML(value)
                case "itunes:author": show.author = PlainText.fromHTML(value)
                case "description": show.summary = PlainText.fromHTML(value)
                case "itunes:summary" where show.summary.isEmpty: show.summary = PlainText.fromHTML(value)
                case "language": show.language = value
                default: break
                }
            } else if parent == "image", name == "url", item == nil, !hasShowImage {
                show.artworkURL = Self.url(value)
            }
        }

        private func finishItem(_ parser: XMLParser) {
            defer { item = nil }
            guard let item, let audio = item.audio else { return }
            let id = known.id + "|" + (item.guid.isEmpty ? audio.absoluteString : item.guid)
            guard ids.insert(id).inserted else { return }
            let summary = item.texts["description"] ?? item.texts["itunes:summary"] ?? item.texts["content:encoded"] ?? ""
            let duration = Times.seconds(item.duration).flatMap { $0 > 0 ? $0 : nil }
            episodes.append(Episode(id: id, showID: known.id, showTitle: show.title,
                                    title: item.title.isEmpty ? "Untitled episode" : item.title,
                                    published: FeedParser.date(item.date), duration: duration, audioURL: audio,
                                    audioType: item.audioType,
                                    summary: PlainText.shortened(PlainText.fromHTML(String(summary.prefix(8000))), to: 4000),
                                    artworkURL: item.artwork, transcripts: item.transcripts, people: item.people))
            if episodes.count >= FeedParser.episodeLimit { parser.abortParsing() }
        }

        private static func url(_ text: String?) -> URL? {
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
                  let url = URL(string: text), let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else { return nil }
            return url
        }
    }
}
