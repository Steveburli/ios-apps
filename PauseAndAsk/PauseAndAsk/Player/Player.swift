import AVFoundation
import MediaPlayer
import Observation
import PauseAndAskKit
import UIKit

/// Plays one downloaded episode, with the Lock Screen controls.
@MainActor
@Observable
final class Player {
    static let backStep: Double = 15
    static let forwardStep: Double = 30

    private(set) var isPlaying = false
    private(set) var isLoaded = false
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    private(set) var problem: String?

    /// Called every few seconds while playing, and on pause and at the end.
    @ObservationIgnored var onProgress: (() -> Void)?

    @ObservationIgnored private let av = AVPlayer()
    @ObservationIgnored private var episode: Episode?
    @ObservationIgnored private var artwork: MPMediaItemArtwork?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var itemObservation: NSKeyValueObservation?
    /// What the listener asked for. A phone call pauses the sound without changing this.
    @ObservationIgnored private var wantsToPlay = false
    @ObservationIgnored private var seeksUnderway = 0
    /// Where to go once the file is open. AVPlayer can't move before that.
    @ObservationIgnored private var pendingSeek: Double?
    @ObservationIgnored private var lastReport: Double = 0

    init() {
        timeObserver = av.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self] now in
            MainActor.assumeIsolated { self?.tick(now.seconds) }
        }
        observations.append(av.observe(\.timeControlStatus) { [weak self] player, _ in
            let playing = player.timeControlStatus != .paused
            Task { @MainActor in self?.playingChanged(playing) }
        })
        let center = NotificationCenter.default
        center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reachedEnd() }
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = AVAudioSession.InterruptionOptions(
                rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated {
                guard let self, type == .ended, options.contains(.shouldResume), self.wantsToPlay else { return }
                self.play()
            }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
            // Headphones came off: stop, and stay stopped.
            guard reason == .oldDeviceUnavailable else { return }
            MainActor.assumeIsolated { self?.pause() }
        }
        setUpRemoteCommands()
    }

    // MARK: - Loading

    func load(_ episode: Episode, file: URL, at start: Double, autoplay: Bool) {
        self.episode = episode
        problem = nil
        artwork = nil
        time = max(0, start)
        pendingSeek = time
        lastReport = time
        // The file's real length comes when it opens. The feed's can be wrong once ads are added.
        duration = 0
        isLoaded = true

        // Exact times matter: moments and transcripts have to land on the same spot.
        let asset = AVURLAsset(url: file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let item = AVPlayerItem(asset: asset)
        itemObservation = item.observe(\.status) { [weak self] item, _ in
            let status = item.status
            Task { @MainActor in
                if status == .readyToPlay { self?.opened(item) }
                if status == .failed { self?.failed(item) }
            }
        }
        av.replaceCurrentItem(with: item)
        Task {
            guard let url = episode.artworkURL, let image = await ArtworkLoader.image(url, pixels: 600),
                  self.episode?.id == episode.id else { return }
            artwork = Player.makeArtwork(image)
            updateNowPlaying()
        }
        updateNowPlaying()
        if autoplay { play() }
    }

    /// Made outside the main actor, because iOS asks for the picture on its own thread.
    private nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    func unload() {
        wantsToPlay = false
        av.pause()
        itemObservation = nil
        av.replaceCurrentItem(with: nil)
        episode = nil
        isLoaded = false
        isPlaying = false
        problem = nil
        time = 0
        duration = 0
        pendingSeek = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func opened(_ item: AVPlayerItem) {
        guard av.currentItem === item else { return }
        let length = item.duration.seconds
        if length.isFinite, length > 0 { duration = length }
        if let target = pendingSeek {
            pendingSeek = nil
            if target > 0 { seek(to: target) }
        }
        updateNowPlaying()
        if wantsToPlay { av.play() }
    }

    private func failed(_ item: AVPlayerItem) {
        guard av.currentItem === item else { return }
        problem = "This episode's file can't be played. Swipe it off your list and download it again."
        wantsToPlay = false
        isPlaying = false
    }

    // MARK: - Controls

    func play() {
        guard isLoaded, problem == nil else { return }
        wantsToPlay = true
        let session = AVAudioSession.sharedInstance()
        do {
            do {
                try session.setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
            } catch {
                try session.setCategory(.playback, mode: .spokenAudio)
            }
            try session.setActive(true)
        } catch {
            // A phone call has the sound. The listener can press play again after it.
            wantsToPlay = false
            return
        }
        // Still opening: `opened` starts it at the right spot.
        guard pendingSeek == nil else { return }
        if duration > 0, time >= duration - 0.5 { seek(to: 0) }
        av.play()
    }

    func pause() {
        wantsToPlay = false
        av.pause()
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    func skip(_ seconds: Double) {
        seek(to: time + seconds)
    }

    func seek(to target: Double) {
        guard isLoaded else { return }
        let limit = duration > 0 ? duration : .greatestFiniteMagnitude
        let target = min(max(0, target), limit)
        time = target
        guard pendingSeek == nil else {
            pendingSeek = target
            return
        }
        seeksUnderway += 1
        av.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.seeksUnderway -= 1
                self.updateNowPlaying()
            }
        }
    }

    // MARK: - What the player reports

    private func tick(_ now: Double) {
        // While a seek is underway the old time still comes in, which would make the bar jump back.
        guard isLoaded, pendingSeek == nil, seeksUnderway == 0, now.isFinite else { return }
        time = now
        if isPlaying, abs(now - lastReport) >= 5 {
            lastReport = now
            onProgress?()
        }
    }

    private func playingChanged(_ playing: Bool) {
        guard isLoaded, playing != isPlaying else { return }
        isPlaying = playing
        updateNowPlaying()
        if !playing { onProgress?() }
    }

    private func reachedEnd() {
        guard isLoaded else { return }
        wantsToPlay = false
        if duration > 0 { time = duration }
        onProgress?()
    }

    // MARK: - Lock Screen

    private func setUpRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        func add(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
            command.addTarget { [weak self] _ in
                Task { @MainActor in
                    if let self { action(self) }
                }
                return .success
            }
        }
        add(commands.playCommand) { $0.play() }
        add(commands.pauseCommand) { $0.pause() }
        add(commands.togglePlayPauseCommand) { $0.togglePlay() }
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: Player.backStep)]
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: Player.forwardStep)]
        add(commands.skipBackwardCommand) { $0.skip(-Player.backStep) }
        add(commands.skipForwardCommand) { $0.skip(Player.forwardStep) }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let episode else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: episode.title,
            MPMediaItemPropertyArtist: episode.showTitle,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - Screenshots

    func showForScreenshot(time: Double, duration: Double, playing: Bool) {
        self.time = time
        self.duration = duration
        isPlaying = playing
        isLoaded = true
    }
}
