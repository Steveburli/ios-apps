import Foundation

/// What the on-device model is told. Its whole window is 4,096 tokens (very roughly 3.7
/// characters each in English) for the instructions, the transcript, the question and the answer.
public enum AskPrompt {
    /// Only our own words go here. The model trusts these over the prompt, so nothing from a
    /// feed, a transcript or the listener belongs in them.
    public static let instructions = """
        You help a listener who paused a podcast to ask a question. You get details about the show and a \
        transcript of what was just said. Write how the people speaking would probably answer.

        Rules:
        - Match their tone, humor and point of view, as shown in the transcript.
        - Base the answer on the transcript. If it doesn't cover the question, say so in a few words, then \
        give their most likely view.
        - Never invent facts, numbers, names, stories or events. Never claim something was said if it isn't \
        in the transcript.
        - Don't use quotation marks around the answer and don't put a name in front of it.
        - Use plain, spoken language. Keep it under 130 words. No lists or headings.
        """

    public static let questionLimit = 500
    public static let answerTokens = 500

    /// Characters of transcript to send on each try. If the first is too much for the model, the next is shorter.
    public static let transcriptLimits = [9000, 5000, 2500]

    public static func prompt(question: String, episode: Episode, transcript: Transcript, span: TimeSpan,
                              transcriptLimit: Int) -> String {
        var lines = ["SHOW: " + PlainText.shortened(episode.showTitle, to: 120)]
        if !episode.showAuthor.isEmpty, episode.showAuthor != episode.showTitle {
            lines.append("MADE BY: " + PlainText.shortened(episode.showAuthor, to: 120))
        }
        lines.append("EPISODE: " + PlainText.shortened(episode.title, to: 200))
        if !episode.people.isEmpty {
            lines.append("PEOPLE: " + PlainText.shortened(episode.people.joined(separator: ", "), to: 200))
        }
        if !episode.summary.isEmpty {
            let about = episode.summary.replacingOccurrences(of: "\n", with: " ")
            lines.append("ABOUT: " + PlainText.shortened(about, to: 500))
        }
        lines.append("")
        lines.append("WHAT WAS JUST SAID (written by a computer, so some words are wrong):")
        lines.append(transcript.text(in: span, limit: transcriptLimit))
        lines.append("")
        lines.append("THE LISTENER ASKS: " + cleaned(question))
        lines.append("")
        lines.append("Write how the speakers would probably answer.")
        return lines.joined(separator: "\n")
    }

    public static func cleaned(_ question: String) -> String {
        String(PlainText.tidy(question).prefix(questionLimit))
    }

    /// Small models like to wrap the whole answer in quotes or start with a label.
    public static func tidyAnswer(_ text: String) -> String {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for label in ["Answer:", "The speakers:", "Speakers:"] where text.hasPrefix(label) {
            text = text.dropFirst(label.count).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let pairs: [(Character, Character)] = [("\"", "\""), ("“", "”")]
        for (open, close) in pairs where text.count > 1 && text.first == open && text.last == close {
            let inside = text.dropFirst().dropLast()
            if !inside.contains(open), !inside.contains(close) { text = String(inside) }
        }
        return text
    }

    /// Languages to try for turning speech into text, best first. Feeds say things like "en",
    /// "en-us" or nothing at all.
    public static func speechLanguages(feed: String?, phone: String) -> [String] {
        let feed = feed?.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "_", with: "-") ?? ""
        guard !feed.isEmpty else { return unique([phone, "en-US"]) }
        let base = feed.split(separator: "-").first.map { $0.lowercased() } ?? feed.lowercased()
        var list = [feed]
        if phone.lowercased().hasPrefix(base) { list.append(phone) }
        if base == "en" { list.append("en-US") }
        // A bare "en" is vaguer than a full match, so try that last.
        if !feed.contains("-"), list.count > 1 { list.append(list.removeFirst()) }
        return unique(list)
    }

    private static func unique(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.lowercased()).inserted }
    }
}
