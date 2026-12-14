import Foundation
import OutboxKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The writing help behind the AI buttons. It only runs when Steve taps one, and only sees the
/// `DraftContext` for the draft in front of him. It never sends, schedules or reads replies.
/// A Claude version could conform to this later and be swapped in at `DraftHelpers.current()`.
protocol DraftHelper {
    /// "Start me off": up to three short openers.
    func openers(for context: DraftContext) async throws -> [String]
    /// "Shorter", "Warmer", "More casual": the draft rewritten one way.
    func rewrite(_ context: DraftContext, style: RewriteStyle) async throws -> String
    /// "Is this OK to send?"
    func check(_ context: DraftContext) async throws -> SendCheckResult
}

enum DraftHelpers {
    /// The on-device helper when Apple Intelligence is ready on this iPhone, else nil
    /// (the AI buttons are hidden and only the rule-based hint shows).
    static func current() -> DraftHelper? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), OnDeviceDraftHelper.isAvailable {
            return OnDeviceDraftHelper()
        }
        #endif
        return nil
    }

    /// A short explanation for Settings.
    static var statusText: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return OnDeviceDraftHelper.statusText
        }
        #endif
        return "Writing help needs iOS 26 and Apple Intelligence."
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct OpenerList {
    @Guide(description: "Three different short opening texts, each under 25 words, casual and in the first person", .count(3))
    var openers: [String]
}

@available(iOS 26.0, *)
@Generable
struct SendCheck {
    @Guide(description: "True when the text is fine to send as it is. Lean strongly toward true.")
    var ok: Bool
    @Guide(description: "At most one short, concrete suggestion. Empty when the text is fine.")
    var suggestion: String
}

/// Apple's on-device model (Foundation Models). Nothing leaves the phone.
@available(iOS 26.0, *)
struct OnDeviceDraftHelper: DraftHelper {
    static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static var statusText: String {
        switch SystemLanguageModel.default.availability {
        case .available:
            return "Apple Intelligence is ready. Writing help runs on this iPhone."
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Turn on Apple Intelligence in the Settings app to use writing help."
        case .unavailable(.modelNotReady):
            return "Apple Intelligence is still getting ready. Try again later."
        case .unavailable(.deviceNotEligible):
            return "This iPhone doesn't support Apple Intelligence, so writing help is hidden."
        default:
            return "Apple Intelligence isn't available right now."
        }
    }

    private func session() -> LanguageModelSession {
        LanguageModelSession(instructions: DraftPrompts.instructions)
    }

    func openers(for context: DraftContext) async throws -> [String] {
        let response = try await session().respond(to: DraftPrompts.openers(context), generating: OpenerList.self)
        return DraftPrompts.cleanOpeners(response.content.openers)
    }

    func rewrite(_ context: DraftContext, style: RewriteStyle) async throws -> String {
        let response = try await session().respond(to: DraftPrompts.rewrite(context, style: style))
        return DraftPrompts.cleanRewrite(response.content)
    }

    func check(_ context: DraftContext) async throws -> SendCheckResult {
        let response = try await session().respond(to: DraftPrompts.review(context), generating: SendCheck.self)
        return SendCheckResult(ok: response.content.ok, suggestion: response.content.suggestion)
    }
}
#endif
