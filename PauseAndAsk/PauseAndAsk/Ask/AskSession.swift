import Foundation
import Observation
import PauseAndAskKit

/// One visit to the Ask screen: a spot in an episode, its words, and the questions asked there.
@MainActor
@Observable
final class AskSession: Identifiable {
    enum Preparation: Equatable {
        case notNeeded
        case working(Transcripts.Step)
        case ready
        case failed(String)
    }

    let id = UUID()
    let episode: Episode
    let time: Double
    let readiness: Answerer.Readiness

    private(set) var preparation: Preparation = .notNeeded
    /// The questions asked on this visit, oldest first. Their text and answers are in the library.
    private(set) var asked: [UUID] = []
    /// The question being answered, and its answer so far.
    private(set) var answering: UUID?
    private(set) var draft = ""
    private(set) var problems: [UUID: String] = [:]

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored private var words: Task<Transcript, Error>?

    var span: TimeSpan { AskWindow.span(at: time) }

    init(model: AppModel, episode: Episode, time: Double) {
        self.model = model
        self.episode = episode
        self.time = time
        readiness = Answerer.readiness
    }

    var tooEarly: Bool { time < AskWindow.minimum }

    /// Starts on the words right away, so they're often ready before the question is typed.
    func start() {
        guard readiness == .ready, !tooEarly, words == nil, !Screenshots.isActive else { return }
        getWords()
    }

    private func getWords() {
        preparation = .working(.listening(0))
        let episode = episode
        words = Task { [model, time] in
            try await model.transcripts.prepare(episode, audio: model.downloads.fileURL(for: episode), at: time) { [weak self] step in
                self?.preparation = .working(step)
            }
        }
        Task { [weak self, words] in
            guard let result = await words?.result else { return }
            switch result {
            case .success: self?.preparation = .ready
            case .failure(let error): self?.preparation = .failed(AskSession.wordsMessage(for: error))
            }
        }
    }

    func ask(_ text: String) {
        let question = AskPrompt.cleaned(text)
        guard !question.isEmpty, answering == nil else { return }
        // Saved first, so a question is never lost.
        let moment = model.addMoment(.question, in: episode, at: time, text: question)
        asked.append(moment.id)
        answer(moment.id, question)
    }

    /// Tries again for a question that has no answer yet.
    func retry(_ moment: Moment) {
        guard answering == nil else { return }
        if !asked.contains(moment.id) { asked.append(moment.id) }
        answer(moment.id, moment.text)
    }

    private func answer(_ id: UUID, _ question: String) {
        problems[id] = nil
        if let message = readiness.message {
            problems[id] = message
            return
        }
        if tooEarly {
            problems[id] = "There's nothing to go on yet. Play a little of the episode, then ask."
            return
        }
        if case .failed = preparation { words = nil }
        if words == nil { getWords() }
        answering = id
        draft = ""
        // Holds on to the session, so closing the screen doesn't lose the answer.
        Task {
            defer {
                answering = nil
                draft = ""
            }
            guard let result = await words?.result else { return }
            let transcript: Transcript
            switch result {
            case .success(let found):
                transcript = found
            case .failure(let error):
                problems[id] = Self.wordsMessage(for: error)
                return
            }
            do {
                guard !transcript.text(in: span, limit: 200).isEmpty else {
                    problems[id] = "There weren't any words to go on in the last 10 minutes of the show."
                    return
                }
                let text = try await Answerer.answer(question, episode: episode, transcript: transcript, span: span) { [weak self] soFar in
                    self?.draft = soFar
                }
                guard !text.isEmpty else {
                    problems[id] = "The AI couldn't finish an answer. Try again."
                    return
                }
                model.updateMoment(id) { $0.answer = text }
            } catch {
                problems[id] = Answerer.message(for: error)
            }
        }
    }

    /// Why the episode couldn't be turned into words.
    private static func wordsMessage(for error: Error) -> String {
        switch error {
        case PhoneTranscriber.Failure.notOnThisPhone:
            return "This iPhone can't turn the episode into words, and the podcast doesn't publish its own."
        case PhoneTranscriber.Failure.language:
            return "Apple's speech tool doesn't know this podcast's language yet."
        case PhoneTranscriber.Failure.unreadable:
            return "The episode's audio couldn't be read. Remove it and download it again."
        case is URLError:
            return Problem.text(for: error, doing: "get Apple's speech tool")
        case is CancellationError:
            return "That was stopped. Try again."
        default:
            return "The episode couldn't be turned into words. Try again."
        }
    }

    // MARK: - Screenshots

    func showForScreenshot(asked: [UUID], preparation: Preparation) {
        self.asked = asked
        self.preparation = preparation
    }
}
