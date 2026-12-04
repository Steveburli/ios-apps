import AppIntents
import DoThisNowKit
import Foundation

/// "What should I do now?" for Siri and Shortcuts. It answers out loud with
/// the one best thing for the time you have and where you are, using the same
/// recommender as "Tell me what to do" (Kit `Engine.voiceAnswer`). The same
/// logic is what an Alexa skill would read from; see ALEXA-PLAN.md.
struct WhatNowIntent: AppIntent {
    static var title: LocalizedStringResource = "What should I do now?"
    static var description = IntentDescription("Says the one best thing to do now, from your priorities, how long things take, the time you have and where you are.")

    @Parameter(title: "Minutes", description: "How much time you have. Leave it empty for “until the next thing on my day”.")
    var minutes: Int?

    @Parameter(title: "Where", description: "Where you are, like “family room”, “kitchen”, “computer” or “out”. Leave it empty to use the Now tab’s place.")
    var place: String?

    @Parameter(title: "Next", description: "Skip what you’re doing now and say what comes after it.", default: false)
    var next: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("What should I do now?") {
            \.$minutes
            \.$place
            \.$next
        }
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        model.refreshNow()
        // A spoken place can carry the time too ("family room for 20 minutes").
        let spoken = VoiceQuery.parse(place ?? "")
        let query = VoiceQuery(minutes: minutes.flatMap { $0 > 0 ? $0 : nil } ?? spoken.minutes,
                               spot: spoken.spot,
                               next: next)
        let answer = model.engine.voiceAnswer(query)
        return .result(dialog: IntentDialog(stringLiteral: answer.text))
    }
}
