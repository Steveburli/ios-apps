import Foundation

/// Reads the transcripts podcasts publish: WebVTT, SRT and the Podcasting 2.0 JSON. Web pages
/// and plain text have no times, so they can't say what was said at a given spot.
public enum TranscriptFormats {
    /// The links worth trying, best first.
    public static func usable(_ links: [TranscriptLink]) -> [TranscriptLink] {
        func rank(_ link: TranscriptLink) -> Int? {
            let type = link.type
            let ending = link.url.pathExtension.lowercased()
            if type.contains("json") || ending == "json" { return 0 }
            if type.contains("vtt") || ending == "vtt" { return 1 }
            if type.contains("srt") || type.contains("subrip") || ending == "srt" { return 2 }
            return nil
        }
        return links.enumerated()
            .compactMap { index, link in rank(link).map { (rank: $0, index: index, link: link) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .map(\.link)
    }

    /// Goes by what's in the file, since feeds often label it wrong. Nil when there are no timed words.
    public static func parse(_ data: Data) -> [TranscriptSegment]? {
        let text = String(decoding: data, as: UTF8.self)
        let start = text.drop { $0.isWhitespace || $0 == "\u{FEFF}" }
        let segments: [TranscriptSegment]
        if start.first == "{" || start.first == "[" {
            segments = json(Data(start.utf8))
        } else if text.contains("-->") {
            segments = cues(text)
        } else {
            return nil
        }
        return segments.isEmpty ? nil : joined(segments)
    }

    // MARK: - WebVTT and SRT

    private static func cues(_ text: String) -> [TranscriptSegment] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var segments: [TranscriptSegment] = []
        var index = 0
        while index < lines.count {
            let sides = lines[index].components(separatedBy: "-->")
            index += 1
            guard sides.count == 2,
                  let start = Times.seconds(sides[0]),
                  // The end can be followed by settings like "align:start".
                  let end = sides[1].split(whereSeparator: \.isWhitespace).first.flatMap({ Times.seconds(String($0)) })
            else { continue }
            var words: [String] = []
            while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).isEmpty,
                  !lines[index].contains("-->") {
                words.append(lines[index])
                index += 1
            }
            let raw = words.joined(separator: " ")
            let clean = PlainText.fromHTML(raw).replacingOccurrences(of: "\n", with: " ")
            guard !clean.isEmpty else { continue }
            segments.append(TranscriptSegment(start: start, end: end, text: clean, speaker: voice(raw)))
        }
        return segments
    }

    /// WebVTT names the speaker as "<v Dana Reyes>".
    private static func voice(_ text: String) -> String? {
        guard let open = text.range(of: "<v"), let close = text[open.upperBound...].firstIndex(of: ">") else { return nil }
        let inside = text[open.upperBound..<close]
        guard let space = inside.firstIndex(where: \.isWhitespace) else { return nil }
        let name = inside[space...].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    // MARK: - JSON

    private struct File: Decodable {
        var segments: [Entry]

        enum CodingKeys: String, CodingKey { case segments }

        init(from decoder: Decoder) throws {
            segments = try decoder.container(keyedBy: CodingKeys.self).list(.segments)
        }
    }

    private struct Entry: Decodable {
        var startTime: Double
        var endTime: Double?
        var body: String
        var speaker: String?
    }

    private static func json(_ data: Data) -> [TranscriptSegment] {
        let entries = (try? JSONDecoder().decode(File.self, from: data))?.segments ?? []
        return entries.compactMap { entry in
            let body = PlainText.tidy(entry.body)
            guard !body.isEmpty else { return nil }
            return TranscriptSegment(start: entry.startTime, end: entry.endTime ?? entry.startTime, text: body,
                                     speaker: entry.speaker.flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    // MARK: -

    /// Some files have one entry per word. Joins them into stretches of up to about 15 seconds.
    static func joined(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        var out: [TranscriptSegment] = []
        for segment in segments.sorted(by: { $0.start < $1.start }) {
            if let last = out.last, last.speaker == segment.speaker, segment.end - last.start <= 15 {
                out[out.count - 1].text += " " + segment.text
                out[out.count - 1].end = max(last.end, segment.end)
            } else {
                out.append(segment)
            }
        }
        return out
    }
}
