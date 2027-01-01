import AVFoundation
import Foundation
import Observation
import OMMKit

/// Runs an interval timer: works out the current part from the start time
/// (never by counting ticks) and speaks each cue through AirPods or the
/// speaker, with a chime when a new part starts. A silent sound keeps the app
/// running with the screen locked so the voice keeps going; it mixes with the
/// person's music and pauses podcasts only while it speaks.
@Observable
@MainActor
final class IntervalRunner {
    private(set) var plan: IntervalPlan?
    /// The planned swim running, instead of `plan`.
    private(set) var swim: SwimPlan?
    /// When the first part starts. A swim's is a few seconds ahead, to get in the water.
    private(set) var startedAt: Date?
    @ObservationIgnored private var total = 0
    private(set) var isDone = false
    /// Goes up at every new part. Drives the haptic.
    private(set) var changeCount = 0

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let speaker = AVSpeechSynthesizer()
    @ObservationIgnored private var keepAlive: AVAudioPlayer?

    var isRunning: Bool {
        startedAt != nil && !isDone
    }

    func elapsed(now: Date) -> Int {
        guard let startedAt else { return 0 }
        let seconds = Int(now.timeIntervalSince(startedAt))
        return min(max(0, seconds), total)
    }

    /// Seconds until the first part, while a swim counts down to its start.
    func secondsUntilStart(now: Date) -> Int {
        guard let startedAt else { return 0 }
        return max(0, Int(startedAt.timeIntervalSince(now).rounded(.up)))
    }

    func segment(now: Date) -> IntervalSegment? {
        plan?.segment(at: elapsed(now: now))
    }

    /// Seconds left in the current part.
    func secondsLeftInSegment(now: Date) -> Int {
        guard let segment = segment(now: now) else { return 0 }
        return max(0, segment.end - elapsed(now: now))
    }

    func fraction(now: Date) -> Double {
        guard total > 0 else { return 0 }
        return Double(elapsed(now: now)) / Double(total)
    }

    func start(_ plan: IntervalPlan, at now: Date = Date()) {
        begin(IntervalCue.cues(for: plan), total: plan.totalSeconds, at: now,
              title: "Intervals done", body: "Nice work. Log your cardio next.")
        self.plan = plan
    }

    /// Starts a planned swim once `lead` seconds have passed.
    func start(_ swim: SwimPlan, lead: Int, at now: Date = Date()) {
        begin(swim.cues(lead: lead), total: swim.totalSeconds, at: now.addingTimeInterval(TimeInterval(lead)),
              title: "Swim done", body: "Nice work. Dry off, then log your laps.")
        self.swim = swim
    }

    /// Cue times are counted from `now`; a cue before it has a negative time.
    private func begin(_ cues: [IntervalCue], total: Int, at now: Date, title: String, body: String) {
        stop()
        self.total = total
        startedAt = now
        isDone = false
        let quiet = Screenshots.isActive
        if !quiet {
            beginAudio()
            RestNotifier.schedule(after: now.timeIntervalSinceNow + TimeInterval(total), title: title, body: body)
        }
        task = Task { [weak self] in
            for cue in cues {
                let due = now.addingTimeInterval(TimeInterval(cue.at))
                let wait = due.timeIntervalSinceNow
                if wait > 0 {
                    try? await Task.sleep(for: .seconds(wait))
                }
                guard !Task.isCancelled, let self else { return }
                // Stay quiet about cues missed while the app was suspended.
                if Date().timeIntervalSince(due) < 2 {
                    self.fire(cue, quiet: quiet)
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.isDone = true
            // Let "Done" finish speaking before letting the music go back to normal.
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self.endAudio()
        }
    }

    /// Stops early, or clears a finished timer.
    func stop() {
        task?.cancel()
        task = nil
        speaker.stopSpeaking(at: .immediate)
        if startedAt != nil { RestNotifier.cancel() }
        endAudio()
        plan = nil
        swim = nil
        total = 0
        startedAt = nil
        isDone = false
    }

    /// Catches up after the app comes back from the background.
    func refresh(now: Date = Date()) {
        if let startedAt, now.timeIntervalSince(startedAt) >= TimeInterval(total) {
            isDone = true
        }
    }

    private func fire(_ cue: IntervalCue, quiet: Bool) {
        if cue.sound == .change {
            changeCount += 1
            if !quiet { Chime.play() }
        }
        guard !quiet else { return }
        let utterance = AVSpeechUtterance(string: cue.text)
        utterance.voice = Self.voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        // After a chime, wait for it to finish before talking.
        utterance.preUtteranceDelay = cue.sound == .change ? 0.7 : 0
        speaker.speak(utterance)
    }

    // MARK: Audio

    private func beginAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt,
                                 options: [.mixWithOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
        Chime.holdsSession = true
        speaker.usesApplicationAudioSession = true
        keepAlive = try? AVAudioPlayer(data: Self.silence, fileTypeHint: AVFileType.wav.rawValue)
        keepAlive?.numberOfLoops = -1
        keepAlive?.play()
    }

    private func endAudio() {
        keepAlive?.stop()
        keepAlive = nil
        guard Chime.holdsSession else { return }
        Chime.holdsSession = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The clearest English voice on the phone: a Premium or Enhanced one if
    /// it's downloaded (Settings > Accessibility > Spoken Content > Voices),
    /// so it sounds less like a computer.
    private static let voice: AVSpeechSynthesisVoice? = {
        let current = AVSpeechSynthesisVoice.currentLanguageCode()
        let language = current.hasPrefix("en") ? current : "en-US"
        let english = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        let best = english.max { a, b in
            if a.quality.rawValue != b.quality.rawValue { return a.quality.rawValue < b.quality.rawValue }
            return (a.language == language ? 1 : 0) < (b.language == language ? 1 : 0)
        }
        return best ?? AVSpeechSynthesisVoice(language: language)
    }()

    /// One second of silence as 16-bit mono WAV, looped to keep the app awake.
    private static let silence: Data = {
        let rate = 8_000
        let byteCount = rate * 2
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount))
        data.append(Data(count: byteCount))
        return data
    }()
}
