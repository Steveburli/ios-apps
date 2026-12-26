import Foundation
import FoundationModels
import PauseAndAskKit

/// Writes answers with Apple's on-device model: free, private and offline.
enum Answerer {
    enum Readiness: Equatable {
        case ready, notOnThisPhone, turnedOff, downloading

        /// Why Ask can't answer, and what to do about it.
        var message: String? {
            switch self {
            case .ready:
                return nil
            case .notOnThisPhone:
                return "AI answers need an iPhone 15 Pro or newer. You can still save your question to My Moments."
            case .turnedOff:
                return "AI answers need Apple Intelligence. Turn it on in Settings, under Apple Intelligence & Siri. Until then, your question is saved to My Moments."
            case .downloading:
                return "Apple Intelligence is still getting ready on this iPhone. Try again in a while. Your question is saved to My Moments."
            }
        }
    }

    static var readiness: Readiness {
        if let forced = Screenshots.readiness { return forced }
        switch SystemLanguageModel.default.availability {
        case .available:
            return .ready
        case .unavailable(.deviceNotEligible):
            return .notOnThisPhone
        case .unavailable(.appleIntelligenceNotEnabled):
            return .turnedOff
        case .unavailable:
            return .downloading
        }
    }

    /// Writes an answer, reporting the text so far as it grows.
    static func answer(_ question: String, episode: Episode, transcript: PauseAndAskKit.Transcript, span: TimeSpan,
                       soFar: @escaping @MainActor (String) -> Void) async throws -> String {
        // Podcasts cover crime, health and politics. The default filter blocks many of those outright;
        // this one lets the model work with the transcript, and it can still decline.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        let options = GenerationOptions(sampling: nil, temperature: 0.7, maximumResponseTokens: AskPrompt.answerTokens)
        var lastError: Error?
        for limit in AskPrompt.transcriptLimits {
            let session = LanguageModelSession(model: model) { AskPrompt.instructions }
            let prompt = AskPrompt.prompt(question: question, episode: episode, transcript: transcript, span: span,
                                          transcriptLimit: limit)
            do {
                var text = ""
                for try await snapshot in session.streamResponse(to: prompt, options: options) {
                    text = snapshot.content
                    await soFar(AskPrompt.tidyAnswer(text))
                }
                return AskPrompt.tidyAnswer(text)
            } catch where isTooLong(error) {
                // Other languages use more tokens per word. Try again with less of the show.
                lastError = error
                await soFar("")
            }
        }
        throw lastError ?? CancellationError()
    }

    private static func isTooLong(_ error: Error) -> Bool {
        if case LanguageModelSession.GenerationError.exceededContextWindowSize = error { return true }
        // iOS 27 has its own error type for this, which this SDK can't name.
        return "\(error)".lowercased().contains("contextsize")
    }

    static func message(for error: Error) -> String {
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal:
                return "Apple's AI won't answer this one. Try asking it another way."
            case .rateLimited, .concurrentRequests:
                return "The AI is busy. Wait a moment and try again."
            case .unsupportedLanguageOrLocale:
                return "Apple's AI doesn't work in this podcast's language yet."
            case .assetsUnavailable:
                return "Apple Intelligence isn't ready on this iPhone yet. Try again in a while."
            default:
                break
            }
        }
        return "The AI couldn't finish an answer. Try again."
    }
}
