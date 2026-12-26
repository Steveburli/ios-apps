import Foundation
import Observation
import PauseAndAskKit

enum AppTab: Hashable {
    case listen, moments
}

/// Owns the library (shows, places, moments) and ties the player, downloads and transcripts together.
@MainActor
@Observable
final class AppModel {
    private(set) var library: Library
    /// The episode in the player, even while it's still downloading.
    private(set) var current: Episode?
    var tab: AppTab = .listen
    var listenPath: [Show] = []
    var playerOpen = false
    /// A problem worth an alert.
    var notice: String?

    let player = Player()
    let downloads: Downloads
    let transcripts: Transcripts

    /// Where to start once the download is done.
    @ObservationIgnored private var startAt: Double = 0
    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private var canSave: Bool
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    /// `sample` is for screenshots: it's shown but never saved.
    init(sample: Library? = nil) {
        store = LibraryStore(folder: AppModel.supportFolder)
        downloads = Downloads(folder: AppModel.supportFolder.appendingPathComponent("audio"))
        transcripts = Transcripts(folder: AppModel.supportFolder.appendingPathComponent("transcripts"))
        canSave = sample == nil
        library = sample ?? Library()
        if sample == nil {
            do {
                let loaded = try store.load()
                library = loaded.library
                if loaded.setAside != nil {
                    notice = "Your saved shows and moments couldn't be read, so the app started fresh. The old file was kept on this iPhone."
                }
            } catch {
                canSave = false
                notice = "Your saved shows and moments couldn't be opened. Close the app and open it again. Nothing new is saved until then."
            }
        }

        downloads.onFinished = { [weak self] id in self?.downloadFinished(id) }
        player.onProgress = { [weak self] in self?.savePlace() }

        if sample == nil { restoreLast() }
    }

    // MARK: - Saving

    private func changed() {
        guard canSave else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func saveNow() {
        guard canSave else { return }
        saveTask?.cancel()
        do {
            try store.save(library)
        } catch {
            notice = "Your changes couldn't be saved. Check that this iPhone has free storage."
        }
    }

    /// Remembers the spot in the current episode. Called every few seconds, on pause, and when the app closes.
    func savePlace() {
        if let current, player.isLoaded {
            library.setPosition(player.time, length: player.duration > 0 ? player.duration : nil, for: current.id)
        }
        saveNow()
    }

    // MARK: - Shows

    func opened(_ show: Show) {
        library.opened(show)
        changed()
    }

    func removeShow(_ show: Show) {
        library.removeShow(show.id)
        changed()
    }

    // MARK: - Playing

    func play(_ episode: Episode, at time: Double? = nil) {
        if current?.id == episode.id, player.isLoaded {
            if let time { player.seek(to: time) }
            player.play()
            return
        }
        if player.isLoaded { savePlace() }
        player.unload()
        current = episode
        library.played(episode, at: Date())
        changed()
        startAt = time ?? library.saved(episode.id)?.position ?? 0
        if downloads.has(episode) {
            load(episode, autoplay: true)
        } else {
            downloads.start(episode)
        }
    }

    func jump(to moment: Moment) {
        guard let episode = library.saved(moment.episodeID)?.episode else { return }
        play(episode, at: moment.replayTime)
        playerOpen = true
    }

    func retryDownload() {
        guard let current else { return }
        downloads.start(current)
    }

    private func load(_ episode: Episode, autoplay: Bool) {
        player.load(episode, file: downloads.fileURL(for: episode), at: startAt, autoplay: autoplay)
    }

    private func downloadFinished(_ id: String) {
        guard let current, current.id == id, !player.isLoaded else { return }
        load(current, autoplay: true)
    }

    /// Puts the last episode back in the player, paused, when the app opens.
    private func restoreLast() {
        guard let last = library.recentEpisodes.first, !last.finished, downloads.has(last.episode) else { return }
        current = last.episode
        startAt = last.position
        load(last.episode, autoplay: false)
    }

    /// Deletes the audio and takes the episode off the list. Its moments stay.
    func remove(_ episode: Episode) {
        if current?.id == episode.id {
            player.unload()
            current = nil
        }
        downloads.delete(episode)
        transcripts.delete(episode)
        library.removeFromRecent(episode.id)
        changed()
    }

    // MARK: - Moments

    @discardableResult
    func addMoment(_ kind: Moment.Kind, in episode: Episode, at time: Double, text: String = "") -> Moment {
        let moment = Moment(episodeID: episode.id, kind: kind, time: time, text: text)
        library.add(moment)
        changed()
        return moment
    }

    func updateMoment(_ id: UUID, _ change: (inout Moment) -> Void) {
        library.updateMoment(id, change)
        changed()
    }

    func removeMoment(_ id: UUID) {
        library.removeMoment(id)
        changed()
    }

    // MARK: - Screenshots

    func showForScreenshot(_ episode: Episode, time: Double, playing: Bool) {
        current = episode
        player.showForScreenshot(time: time, duration: episode.duration ?? 3000, playing: playing)
    }

    func showDownloadForScreenshot(_ episode: Episode) {
        player.unload()
        current = episode
        downloads.showForScreenshot(episode.id, .running(0.43))
    }
}
