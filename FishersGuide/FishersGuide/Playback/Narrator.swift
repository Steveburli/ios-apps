import AVFoundation
import CallKit
import Foundation
import GuideKit
import MediaPlayer
import Observation

/// Speaks stories aloud, or plays a recorded clip when the stop has one. It ducks music
/// and podcasts while talking, then hands the audio back.
@MainActor
@Observable
final class Narrator: NSObject {
    enum State: Equatable { case idle, speaking, paused }

    private(set) var state: State = .idle
    /// What's on right now (or paused).
    private(set) var current: Narration?

    /// Words per minute feel: 0.4…0.6 of AVSpeechUtterance's range.
    var rate: Float = 0.5
    var voiceIdentifier: String?

    /// Called on the main actor when a narration ends on its own (not when stopped).
    var onFinish: ((Narration) -> Void)?
    /// Called when a call (or anything else that took the audio) lasted so long that the story
    /// was dropped before most of it was heard.
    var onCutOff: ((Narration) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    /// The utterance or clip now playing, so a late callback from an old one is ignored.
    private var playingID: ObjectIdentifier?

    /// How long an interrupted story waits to carry on before it's dropped.
    private static let interruptionPatience = 20
    @ObservationIgnored private let calls = CXCallObserver()
    /// Something else took the audio and iOS hasn't said it's over.
    @ObservationIgnored private var audioTaken = false
    /// The current story was cut into, so it needs a fresh start from the last sentence.
    @ObservationIgnored private var needsRestart = false
    /// The interruption paused the story (not the person), so it should carry on by itself.
    @ObservationIgnored private var waitingToResume = false
    /// iOS said the interruption is over and playing again is fine.
    @ObservationIgnored private var mayResume = false
    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    /// Where the utterance now playing starts in the full script (UTF-16).
    @ObservationIgnored private var scriptOffset = 0
    /// The word being spoken, as a place in the full script (UTF-16).
    @ObservationIgnored private var spokenOffset = 0

    struct Narration: Equatable, Identifiable {
        let id = UUID()
        var stopID: String
        var title: String
        var script: String
        var audioFile: String?
        var isTeaser: Bool
    }

    override init() {
        super.init()
        synthesizer.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(audioInterrupted(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
        setUpRemoteCommands()
    }

    /// Screenshots only: shows a story as paused without making a sound.
    func showForScreenshot(_ narration: Narration) {
        current = narration
        state = .paused
    }

    var isBusy: Bool { state != .idle }

    /// False during a phone call, or while something else still holds the audio. A story
    /// started then would go unheard.
    func canStartStory() -> Bool {
        if calls.calls.contains(where: { !$0.hasEnded }) { return false }
        if audioTaken {
            // iOS doesn't always say when an interruption ends, so ask by trying.
            guard activateSession() else { return false }
            deactivateSession()
            audioTaken = false
        }
        return true
    }

    func play(_ narration: Narration) {
        stopAll(notify: false)
        current = narration
        spokenOffset = 0
        activateSession()
        if let file = narration.audioFile, let url = Self.bundledAudio(file),
           let player = try? AVAudioPlayer(contentsOf: url) {
            self.player = player
            player.delegate = self
            playingID = ObjectIdentifier(player)
            player.play()
        } else {
            speak(narration.script, from: 0)
        }
        state = .speaking
        updateNowPlaying()
    }

    /// Speaks the script from a sentence start (a UTF-16 offset).
    private func speak(_ script: String, from offset: Int) {
        let utterance = AVSpeechUtterance(string: (script as NSString).substring(from: offset))
        utterance.rate = rate
        utterance.prefersAssistiveTechnologySettings = false
        utterance.postUtteranceDelay = 0.4
        if let voiceIdentifier, let voice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) {
            utterance.voice = voice
        } else {
            utterance.voice = Self.bestDefaultVoice
        }
        scriptOffset = offset
        playingID = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    func togglePause() {
        switch state {
        case .speaking:
            if let player { player.pause() } else { synthesizer.pauseSpeaking(at: .word) }
            state = .paused
            updateNowPlaying()
        case .paused where needsRestart:
            restartFromLastSentence()
        case .paused:
            if let player { player.play() } else { synthesizer.continueSpeaking() }
            state = .speaking
            updateNowPlaying()
        case .idle:
            break
        }
    }

    /// Stops without counting as finished.
    func stop() {
        stopAll(notify: false)
    }

    private func stopAll(notify: Bool) {
        let ending = current
        endWait()
        needsRestart = false
        player?.stop()
        player = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        current = nil
        playingID = nil
        state = .idle
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        deactivateSession()
        if notify, let ending { onFinish?(ending) }
    }

    fileprivate func finishedNaturally(_ id: ObjectIdentifier) {
        guard id == playingID else { return }
        stopAll(notify: true)
    }

    // MARK: - Interruptions (calls, Siri, spoken directions)

    private func interruptionBegan() {
        audioTaken = true
        guard current != nil else { return }
        needsRestart = true
        guard state == .speaking else { return } // paused by hand: stays that way
        if let player { player.pause() } else { synthesizer.pauseSpeaking(at: .immediate) }
        state = .paused
        updateNowPlaying()
        waitingToResume = true
        mayResume = false
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            for _ in 0..<Self.interruptionPatience {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.waitingToResume else { return }
                if self.mayResume { self.restartFromLastSentence() }
                if !self.waitingToResume { return }
            }
            self?.giveUp()
        }
    }

    private func interruptionEnded(shouldResume: Bool) {
        audioTaken = false
        guard waitingToResume, shouldResume else { return }
        mayResume = true
        restartFromLastSentence()
    }

    /// Carries on with the sentence that was cut off. Stays paused if the audio isn't free yet.
    private func restartFromLastSentence() {
        guard let current, state == .paused, activateSession() else { return }
        endWait()
        audioTaken = false
        needsRestart = false
        if let player {
            player.currentTime = max(0, player.currentTime - 2)
            player.play()
        } else {
            let offset = Script.sentenceStart(in: current.script, before: spokenOffset)
            playingID = nil // ignore callbacks from the old utterance
            synthesizer.stopSpeaking(at: .immediate)
            speak(current.script, from: offset)
        }
        state = .speaking
        updateNowPlaying()
    }

    /// The place is behind you by now: drop the story so the next one can play.
    private func giveUp() {
        guard waitingToResume, let ending = current else { return }
        let heard: Double
        if let player {
            heard = player.duration > 0 ? player.currentTime / player.duration : 0
        } else {
            heard = Double(spokenOffset) / Double(max(1, ending.script.utf16.count))
        }
        stopAll(notify: false)
        if heard < 0.7 { onCutOff?(ending) }
    }

    private func endWait() {
        waitingToResume = false
        mayResume = false
        resumeTask?.cancel()
        resumeTask = nil
    }

    fileprivate func willSpeak(_ location: Int, of id: ObjectIdentifier) {
        guard id == playingID else { return }
        spokenOffset = scriptOffset + location
    }

    // MARK: - Audio session

    /// False when something with priority, like a phone call, holds the audio.
    @discardableResult
    private func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio,
                                 options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        do {
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    @objc nonisolated private func audioInterrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let options = AVAudioSession.InterruptionOptions(
            rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        Task { @MainActor in
            switch type {
            case .began: self.interruptionBegan()
            case .ended: self.interruptionEnded(shouldResume: options.contains(.shouldResume))
            @unknown default: break
            }
        }
    }

    // MARK: - Lock Screen and car controls

    private func updateNowPlaying() {
        guard let current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyArtist: "Fishers Guide",
            MPNowPlayingInfoPropertyPlaybackRate: state == .speaking ? 1.0 : 0.0,
        ]
    }

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self, self.state != .idle else { return .noActionableNowPlayingItem }
            self.togglePause()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            if self.waitingToResume {
                self.endWait() // pressed during a call: stay paused afterwards
                return .success
            }
            guard self.state == .speaking else { return .commandFailed }
            self.togglePause()
            return .success
        }
        center.playCommand.addTarget { [weak self] _ in
            guard let self, self.state == .paused else { return .commandFailed }
            self.togglePause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            guard let self, self.state != .idle else { return .commandFailed }
            self.onSkipRequest?()
            return .success
        }
    }

    /// The car's or headphones' "next" button: the model decides what comes after.
    var onSkipRequest: (() -> Void)?

    // MARK: - Voices

    static func bundledAudio(_ name: String) -> URL? {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        return Bundle.main.url(forResource: base, withExtension: ext.isEmpty ? nil : ext)
    }

    /// The nicest installed US English voice: premium, then enhanced, then default.
    static var bestDefaultVoice: AVSpeechSynthesisVoice? {
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }
        return english.first { $0.quality == .premium }
            ?? english.first { $0.quality == .enhanced }
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }
}

extension Narrator: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finishedNaturally(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        let location = characterRange.location
        Task { @MainActor in self.willSpeak(location, of: id) }
    }
}

extension Narrator: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in self.finishedNaturally(id) }
    }
}
