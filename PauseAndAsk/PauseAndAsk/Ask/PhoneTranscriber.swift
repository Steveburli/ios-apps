import AVFoundation
import Speech
import PauseAndAskKit

/// Turns part of a downloaded episode into text with Apple's on-device speech model. Nothing
/// leaves the phone.
enum PhoneTranscriber {
    enum Failure: Error {
        case notOnThisPhone
        case language
        case unreadable
    }

    static var isAvailable: Bool { SpeechTranscriber.isAvailable }

    /// `gettingModel` is called when Apple's speech model has to be downloaded first (once per language).
    static func transcribe(file url: URL, span: TimeSpan, language: String?,
                           gettingModel: @escaping @Sendable () -> Void) async throws -> [TranscriptSegment] {
        guard SpeechTranscriber.isAvailable else { throw Failure.notOnThisPhone }

        var found: Locale?
        for name in AskPrompt.speechLanguages(feed: language, phone: Locale.current.identifier(.bcp47)) where found == nil {
            found = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: name))
        }
        guard let locale = found else { throw Failure.language }

        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            gettingModel()
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw Failure.notOnThisPhone
        }

        let audio = try await Task.detached(priority: .userInitiated) {
            try read(url, span: span, as: format)
        }.value
        try Task.checkCancellation()
        guard !audio.isEmpty else { return [] }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let results = Task {
            var segments: [TranscriptSegment] = []
            for try await result in transcriber.results where result.isFinal {
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                // The analyzer counts from the start of the piece it was given.
                let start = span.start + result.range.start.seconds
                let end = span.start + result.range.end.seconds
                guard !text.isEmpty, start.isFinite, end.isFinite else { continue }
                segments.append(TranscriptSegment(start: start, end: end, text: text))
            }
            return segments
        }
        let (input, feeder) = AsyncStream.makeStream(of: AnalyzerInput.self)
        for buffer in audio { feeder.yield(AnalyzerInput(buffer: buffer)) }
        feeder.finish()
        do {
            if let last = try await analyzer.analyzeSequence(input) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            results.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await results.value
    }

    /// Reads a span of the file in the format the speech model wants (16 kHz mono, so five
    /// minutes is about 10 MB).
    static func read(_ url: URL, span: TimeSpan, as format: AVAudioFormat) throws -> [AVAudioPCMBuffer] {
        let file = try AVAudioFile(forReading: url)
        let source = file.processingFormat
        let rate = source.sampleRate
        let first = AVAudioFramePosition(span.start * rate)
        guard first < file.length else { return [] }
        file.framePosition = first
        var left = min(AVAudioFramePosition(span.length * rate), file.length - first)

        guard let converter = AVAudioConverter(from: source, to: format) else { throw Failure.unreadable }
        // Two hosts can be on separate sides; mix them so neither is lost.
        converter.downmix = true
        converter.primeMethod = .none

        let step: AVAudioFrameCount = 65_536
        var out: [AVAudioPCMBuffer] = []
        while left > 0 {
            guard let chunk = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: step) else { throw Failure.unreadable }
            do {
                try file.read(into: chunk, frameCount: AVAudioFrameCount(min(AVAudioFramePosition(step), left)))
            } catch {
                // Some files end a little before they say they do. Use what was read.
                if out.isEmpty { throw error }
                break
            }
            guard chunk.frameLength > 0 else { break }
            left -= AVAudioFramePosition(chunk.frameLength)
            if let converted = try convert(chunk, with: converter, to: format) { out.append(converted) }
        }
        if let tail = try convert(nil, with: converter, to: format) { out.append(tail) }
        return out
    }

    /// Hands the converter one chunk, or nil to get the last bit out.
    private static func convert(_ chunk: AVAudioPCMBuffer?, with converter: AVAudioConverter,
                                to format: AVAudioFormat) throws -> AVAudioPCMBuffer? {
        let frames = Double(chunk?.frameLength ?? 0) * format.sampleRate / converter.inputFormat.sampleRate
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames) + 4096) else {
            throw Failure.unreadable
        }
        let supply = OneTimeSupply(chunk)
        var problem: NSError?
        let status = converter.convert(to: out, error: &problem) { _, state in
            if let next = supply.take() {
                state.pointee = .haveData
                return next
            }
            state.pointee = supply.wasEmpty ? .endOfStream : .noDataNow
            return nil
        }
        if status == .error { throw problem ?? Failure.unreadable }
        return out.frameLength > 0 ? out : nil
    }

    private final class OneTimeSupply: @unchecked Sendable {
        let wasEmpty: Bool
        private var buffer: AVAudioPCMBuffer?

        init(_ buffer: AVAudioPCMBuffer?) {
            self.buffer = buffer
            wasEmpty = buffer == nil
        }

        func take() -> AVAudioPCMBuffer? {
            defer { buffer = nil }
            return buffer
        }
    }
}
