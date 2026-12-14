import Foundation

/// Everything the AI helper is allowed to see for one draft: the type, the recipients' first
/// names, their open follow-up notes and Steve's current words. Nothing about anyone else.
public struct DraftContext: Equatable, Sendable {
    public var type: MessageType
    public var firstNames: [String]
    public var followUpNotes: [String]
    public var draft: String

    public init(type: MessageType, firstNames: [String], followUpNotes: [String], draft: String) {
        self.type = type
        self.firstNames = firstNames
        self.followUpNotes = followUpNotes
        self.draft = draft
    }

    public var hasEmoji: Bool {
        draft.unicodeScalars.contains { $0.properties.isEmojiPresentation }
    }
}

public enum RewriteStyle: String, CaseIterable, Sendable {
    case shorter, warmer, casual

    public var label: String {
        switch self {
        case .shorter: return "Shorter"
        case .warmer: return "Warmer"
        case .casual: return "More casual"
        }
    }

    var instruction: String {
        switch self {
        case .shorter: return "Make it shorter. Cut extra words but keep every fact and the meaning."
        case .warmer: return "Make it a little warmer and more personal, without getting sappy. Keep every fact and the meaning."
        case .casual: return "Make it more casual and relaxed, like a quick text between friends. Keep every fact and the meaning."
        }
    }
}

/// The result of "Is this OK to send?".
public struct SendCheckResult: Equatable, Sendable {
    public var ok: Bool
    public var suggestion: String?

    public init(ok: Bool, suggestion: String?) {
        self.ok = ok
        let trimmed = suggestion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.suggestion = trimmed.isEmpty ? nil : trimmed
    }
}

/// The words sent to the on-device model. Kept here so they can be tested without the model.
public enum DraftPrompts {
    public static let instructions = """
    You help Steve write short text messages to his friends. He tends to overthink texts, so keep things \
    simple and natural. Write in the first person as Steve, casually, the way people really text. \
    Never invent facts, plans or news that aren't in the notes or the draft. Don't add hashtags or sign-offs.
    """

    static func about(_ context: DraftContext) -> String {
        var lines: [String] = []
        let who = context.firstNames.isEmpty ? "a friend" : TextBits.names(context.firstNames)
        lines.append("Message type: \(context.type.label).")
        lines.append("To: \(who).")
        if !context.followUpNotes.isEmpty {
            lines.append("Steve's notes to follow up on:")
            lines.append(contentsOf: context.followUpNotes.map { "- \($0)" })
        }
        return lines.joined(separator: "\n")
    }

    static func emojiRule(_ context: DraftContext) -> String {
        context.hasEmoji ? "Emoji are fine, since the draft has some." : "Don't use emoji."
    }

    /// "Start me off": three openers under 25 words each.
    public static func openers(_ context: DraftContext) -> String {
        var prompt = about(context) + "\n"
        let draft = context.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !draft.isEmpty {
            prompt += "What Steve has so far:\n\(draft)\n"
        }
        prompt += "Write 3 different short openers Steve could send, each under 25 words. \(emojiRule(context))"
        return prompt
    }

    public static func rewrite(_ context: DraftContext, style: RewriteStyle) -> String {
        """
        \(about(context))
        Steve's draft:
        \(context.draft)

        Rewrite the draft one way. \(style.instruction) \(emojiRule(context)) Reply with only the new message.
        """
    }

    public static func review(_ context: DraftContext) -> String {
        """
        \(about(context))
        Steve's draft:
        \(context.draft)

        Is this OK to send as is? Lean strongly toward yes: a plain, friendly text is good enough. \
        Say not OK only if it could easily be misread or hurt someone. Give at most one short suggestion, \
        or none if it's fine.
        """
    }

    /// Cleans a rewrite: drops wrapping quotes and a leading label the model sometimes adds.
    public static func cleanRewrite(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for label in ["Rewritten message:", "Rewrite:", "Message:", "New message:"] where t.hasPrefix(label) {
            t = String(t.dropFirst(label.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let quotes: [(Character, Character)] = [("\"", "\""), ("“", "”")]
        for (open, close) in quotes where t.count >= 2 && t.first == open && t.last == close {
            t = String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }

    /// Keeps up to three non-empty, distinct openers.
    public static func cleanOpeners(_ openers: [String]) -> [String] {
        var seen = Set<String>()
        return openers.map(cleanRewrite).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.prefix(3).map { $0 }
    }
}
