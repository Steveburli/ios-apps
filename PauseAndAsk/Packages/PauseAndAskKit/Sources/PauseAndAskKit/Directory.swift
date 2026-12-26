import Foundation

/// Apple's free podcast directory (the iTunes Search API).
public enum Directory {
    public static func searchURL(_ words: String, country: String? = nil, limit: Int = 40) -> URL? {
        let term = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return nil }
        var parts = URLComponents(string: "https://itunes.apple.com/search")
        parts?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "podcast"),
            URLQueryItem(name: "entity", value: "podcast"),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        if let country, country.count == 2 {
            parts?.queryItems?.append(URLQueryItem(name: "country", value: country.uppercased()))
        }
        // URLComponents leaves "+" alone, and the server reads it as a space.
        if let query = parts?.percentEncodedQuery {
            parts?.percentEncodedQuery = query.replacingOccurrences(of: "+", with: "%2B")
        }
        return parts?.url
    }

    private struct Answer: Decodable {
        var results: [Result]

        enum CodingKeys: String, CodingKey { case results }

        init(from decoder: Decoder) throws {
            results = try decoder.container(keyedBy: CodingKeys.self).list(.results)
        }
    }

    private struct Result: Decodable {
        var collectionName: String?
        var artistName: String?
        var feedUrl: String?
        var artworkUrl600: String?
        var artworkUrl100: String?
    }

    /// The shows in a search answer. Shows without a public feed can't be played, so they're left out.
    public static func shows(from data: Data) throws -> [Show] {
        var seen = Set<String>()
        return try JSONDecoder().decode(Answer.self, from: data).results.compactMap { result in
            guard let feed = result.feedUrl.flatMap({ URL(string: $0) }), seen.insert(feed.absoluteString).inserted
            else { return nil }
            return Show(feedURL: feed, title: result.collectionName ?? "Podcast", author: result.artistName ?? "",
                        artworkURL: (result.artworkUrl600 ?? result.artworkUrl100).flatMap { URL(string: $0) })
        }
    }
}
