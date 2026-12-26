import Foundation

/// A stretch of an episode, in seconds.
public struct TimeSpan: Codable, Equatable, Hashable, Sendable {
    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = max(start, end)
    }

    public var length: Double { end - start }
}

public struct TranscriptSegment: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var text: String
    public var speaker: String?

    public init(start: Double, end: Double, text: String, speaker: String? = nil) {
        self.start = start
        self.end = max(start, end)
        self.text = text
        self.speaker = speaker
    }
}

/// The words of an episode, or of the parts turned into text so far.
public struct Transcript: Codable, Equatable, Sendable {
    public private(set) var segments: [TranscriptSegment]
    /// The parts done so far, in order and not overlapping.
    public private(set) var covered: [TimeSpan]
    /// From the podcast's own feed, so nothing is missing.
    public private(set) var isComplete: Bool

    public init() {
        segments = []
        covered = []
        isComplete = false
    }

    /// A finished transcript from the feed.
    public init(complete segments: [TranscriptSegment]) {
        self.segments = segments.sorted { $0.start < $1.start }
        covered = []
        isComplete = true
    }

    /// Gaps shorter than this aren't worth another pass.
    static let ignoredGap: Double = 1.5

    /// The parts of a span that still need turning into text.
    public func gaps(in span: TimeSpan) -> [TimeSpan] {
        guard !isComplete else { return [] }
        var gaps: [TimeSpan] = []
        var cursor = span.start
        for part in covered where part.end > span.start && part.start < span.end {
            if part.start - cursor > Transcript.ignoredGap { gaps.append(TimeSpan(start: cursor, end: part.start)) }
            cursor = max(cursor, part.end)
        }
        if span.end - cursor > Transcript.ignoredGap { gaps.append(TimeSpan(start: cursor, end: span.end)) }
        return gaps
    }

    /// Adds what was heard in a span, even if that was nothing (music, silence).
    public mutating func add(_ new: [TranscriptSegment], covering span: TimeSpan) {
        segments = (segments + new).sorted { $0.start < $1.start }
        var merged: [TimeSpan] = []
        for part in (covered + [span]).sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, part.start <= last.end + 0.01 {
                merged[merged.count - 1].end = max(last.end, part.end)
            } else {
                merged.append(part)
            }
        }
        covered = merged
    }

    /// The words in a span as text, with a new line when the speaker changes. When it's too long,
    /// the oldest words go first, because the question is about what was just said.
    public func text(in span: TimeSpan, limit: Int) -> String {
        let wanted = segments.filter { $0.end > span.start && $0.start < span.end }
        var kept: [TranscriptSegment] = []
        var count = 0
        for segment in wanted.reversed() {
            let size = segment.text.count + 1 + (segment.speaker?.count ?? 0)
            if count + size > limit {
                if kept.isEmpty {
                    var part = segment
                    part.text = String(segment.text.suffix(max(0, limit - (segment.speaker?.count ?? 0) - 2)))
                    kept.append(part)
                }
                break
            }
            count += size
            kept.append(segment)
        }
        var out = ""
        var speaker: String?
        for segment in kept.reversed() {
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if let name = segment.speaker, name != speaker {
                out += (out.isEmpty ? "" : "\n") + name + ": " + text
                speaker = name
            } else {
                out += (out.isEmpty ? "" : " ") + text
            }
        }
        return out
    }
}

/// What a question can use: about the last ten minutes.
public enum AskWindow {
    public static let length: Double = 600
    /// Before this there's nothing to go on.
    public static let minimum: Double = 15
    /// The longest piece turned into text in one go.
    static let pieceLength: Double = 300

    public static func span(at time: Double) -> TimeSpan {
        TimeSpan(start: max(0, time - length), end: max(0, time))
    }

    /// The missing parts in pieces, newest first, so what was just said is ready soonest.
    public static func pieces(for transcript: Transcript, at time: Double) -> [TimeSpan] {
        transcript.gaps(in: span(at: time)).reversed().flatMap { gap -> [TimeSpan] in
            var pieces: [TimeSpan] = []
            var end = gap.end
            while end - gap.start > Transcript.ignoredGap {
                // Don't leave a tiny piece at the front.
                let start = end - gap.start <= pieceLength * 1.2 ? gap.start : end - pieceLength
                pieces.append(TimeSpan(start: start, end: end))
                end = start
            }
            return pieces
        }
    }
}
