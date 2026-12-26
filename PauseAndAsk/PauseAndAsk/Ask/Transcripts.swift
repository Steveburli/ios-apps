import Foundation
import PauseAndAskKit

/// Keeps each episode's words, as far as they've been worked out, and gets the missing parts.
@MainActor
final class Transcripts {
    enum Step: Equatable, Sendable {
        case checkingFeed
        case gettingModel
        /// How much of what's needed is done, 0 to 1.
        case listening(Double)
    }

    private let folder: URL
    private var loaded: [String: Transcript] = [:]
    private var feedTried: Set<String> = []
    private var running: [String: Task<Transcript, Error>] = [:]

    init(folder: URL) {
        self.folder = folder
    }

    private func fileURL(_ episode: Episode) -> URL {
        folder.appendingPathComponent(StableID.fileSafe(episode.id) + ".json")
    }

    private func transcript(for episode: Episode) -> Transcript {
        if let found = loaded[episode.id] { return found }
        let found = (try? Data(contentsOf: fileURL(episode))).flatMap { try? JSONDecoder().decode(Transcript.self, from: $0) }
        loaded[episode.id] = found
        return found ?? Transcript()
    }

    private func keep(_ transcript: Transcript, for episode: Episode) {
        loaded[episode.id] = transcript
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(transcript).write(to: fileURL(episode), options: .atomic)
    }

    func delete(_ episode: Episode) {
        running[episode.id]?.cancel()
        loaded[episode.id] = nil
        feedTried.remove(episode.id)
        try? FileManager.default.removeItem(at: fileURL(episode))
    }

    /// The words of about the last ten minutes before `time`.
    func prepare(_ episode: Episode, audio: URL, at time: Double,
                 step: @escaping @MainActor (Step) -> Void) async throws -> Transcript {
        // One at a time per episode, so the same part isn't done twice.
        while let earlier = running[episode.id] { _ = await earlier.result }
        let task = Task { () throws -> Transcript in
            defer { running[episode.id] = nil }
            return try await work(episode, audio: audio, at: time, step: step)
        }
        running[episode.id] = task
        return try await task.value
    }

    private func work(_ episode: Episode, audio: URL, at time: Double,
                      step: @escaping @MainActor (Step) -> Void) async throws -> Transcript {
        var transcript = transcript(for: episode)
        if AskWindow.pieces(for: transcript, at: time).isEmpty { return transcript }

        let links = TranscriptFormats.usable(episode.transcripts)
        if !links.isEmpty, feedTried.insert(episode.id).inserted {
            step(.checkingFeed)
            for link in links {
                guard let data = try? await Web.get(link.url), let segments = TranscriptFormats.parse(data) else { continue }
                transcript = Transcript(complete: segments)
                keep(transcript, for: episode)
                return transcript
            }
        }

        let pieces = AskWindow.pieces(for: transcript, at: time)
        let total = pieces.reduce(0) { $0 + $1.length }
        var done = 0.0
        for piece in pieces {
            step(.listening(done / total))
            let segments = try await PhoneTranscriber.transcribe(file: audio, span: piece, language: episode.language) {
                Task { @MainActor in step(.gettingModel) }
            }
            try Task.checkCancellation()
            transcript.add(segments, covering: piece)
            keep(transcript, for: episode)
            done += piece.length
        }
        return transcript
    }
}
