import Foundation
import PauseAndAskKit

/// Searching, and reading feeds.
enum Web {
    static func search(_ words: String) async throws -> [Show] {
        guard let url = Directory.searchURL(words, country: Locale.current.region?.identifier) else { return [] }
        return try Directory.shows(from: await get(url))
    }

    static func feed(for show: Show) async throws -> Feed {
        let data = try await get(show.feedURL)
        // Some feeds are many megabytes, so this stays off the main thread.
        return try await Task.detached(priority: .userInitiated) {
            try FeedParser.parse(data, known: show)
        }.value
    }

    static func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.cachePolicy = .reloadRevalidatingCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
