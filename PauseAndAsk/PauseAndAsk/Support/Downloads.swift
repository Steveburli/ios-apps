import Foundation
import Observation
import PauseAndAskKit

/// Downloads episodes, also while the app is in the background.
@MainActor
@Observable
final class Downloads: NSObject {
    enum State: Equatable {
        /// 0 to 1, or nil when the size isn't known.
        case running(Double?)
        case failed(String)
    }

    /// By episode ID. Episodes that are done or were never asked for have no entry.
    private(set) var states: [String: State] = [:]
    /// Names of the files already here.
    private(set) var files: Set<String>

    @ObservationIgnored var onFinished: ((String) -> Void)?
    @ObservationIgnored private var session: URLSession!
    /// For when iOS's background download service isn't working. It only runs while the app is open.
    @ObservationIgnored private var plainSession: URLSession!
    @ObservationIgnored let folder: URL

    /// Handed over by iOS when it wakes the app for a finished download.
    static var backgroundEventsDone: (() -> Void)?

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Episodes can be downloaded again, so they stay out of iCloud backups.
        var folderURL = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folderURL.setResourceValues(values)
        files = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        super.init()

        let configuration = URLSessionConfiguration.background(withIdentifier: "com.steveburlison.pauseandask.downloads")
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        plainSession = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        session.getAllTasks { [weak self] tasks in
            let ids = tasks.filter { $0.state == .running }.compactMap { Label($0)?.episodeID }
            Task { @MainActor in
                for id in ids where self?.states[id] == nil { self?.states[id] = .running(nil) }
            }
        }
    }

    func has(_ episode: Episode) -> Bool {
        files.contains(episode.fileName)
    }

    func fileURL(for episode: Episode) -> URL {
        folder.appendingPathComponent(episode.fileName)
    }

    func start(_ episode: Episode) {
        if case .running = states[episode.id] { return }
        guard !has(episode) else { return }
        states[episode.id] = .running(nil)
        let task = session.downloadTask(with: episode.audioURL)
        task.taskDescription = Label(fileName: episode.fileName, episodeID: episode.id).text
        if let size = Int64(exactly: episode.duration ?? 0), size > 0 {
            // A rough guess (128 kbps) so iOS can plan. The real size replaces it.
            task.countOfBytesClientExpectsToReceive = size * 16_000
        }
        task.resume()
    }

    func delete(_ episode: Episode) {
        for session in [session, plainSession] {
            session?.getAllTasks { tasks in
                for task in tasks where Label(task)?.episodeID == episode.id { task.cancel() }
            }
        }
        states[episode.id] = nil
        files.remove(episode.fileName)
        try? FileManager.default.removeItem(at: fileURL(for: episode))
    }

    fileprivate func startPlainly(_ label: Label, _ request: URLRequest) {
        // Not if it was removed in the meantime.
        guard states[label.episodeID] != nil else { return }
        let task = plainSession.downloadTask(with: request)
        task.taskDescription = label.text
        task.resume()
    }

    fileprivate func progressed(_ id: String, _ fraction: Double?) {
        // Only while it's running, so a late report can't bring back a finished one.
        guard case .running(let old) = states[id] else { return }
        if let old, let fraction, fraction - old < 0.01 { return }
        states[id] = .running(fraction)
    }

    fileprivate func finished(_ label: Label) {
        states[label.episodeID] = nil
        files.insert(label.fileName)
        onFinished?(label.episodeID)
    }

    fileprivate func failed(_ id: String, _ message: String) {
        states[id] = .failed(message)
    }

    /// For screenshots.
    func showForScreenshot(_ id: String, _ state: State) {
        states[id] = state
    }

    /// What a download is for. It travels with the task, so it's known even after a restart.
    fileprivate struct Label {
        var fileName: String
        var episodeID: String

        var text: String { fileName + "\n" + episodeID }

        init(fileName: String, episodeID: String) {
            self.fileName = fileName
            self.episodeID = episodeID
        }

        init?(_ task: URLSessionTask) {
            guard let parts = task.taskDescription?.split(separator: "\n", maxSplits: 1), parts.count == 2 else { return nil }
            fileName = String(parts[0])
            episodeID = String(parts[1])
        }
    }
}

extension Downloads: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData written: Int64,
                                totalBytesWritten total: Int64, totalBytesExpectedToWrite expected: Int64) {
        guard let label = Label(downloadTask) else { return }
        let fraction = expected > 0 ? min(1, Double(total) / Double(expected)) : nil
        Task { @MainActor in self.progressed(label.episodeID, fraction) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let label = Label(downloadTask) else { return }
        let response = downloadTask.response as? HTTPURLResponse
        let status = response?.statusCode ?? 200
        // A web page instead of audio. Not all text types: some servers label audio "text/plain".
        let isPage = response?.mimeType?.lowercased() == "text/html"
        guard (200..<300).contains(status), !isPage else {
            Task { @MainActor in self.failed(label.episodeID, "The podcast's server didn't send the episode. It may have been taken down.") }
            return
        }
        // iOS deletes the temporary file when this returns, so move it right away.
        let destination = folder.appendingPathComponent(label.fileName)
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            Task { @MainActor in self.finished(label) }
        } catch {
            Task { @MainActor in self.failed(label.episodeID, "The episode couldn't be saved. Check that this iPhone has free storage.") }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let label = Label(task) else { return }
        let code = (error as? URLError)?.code
        if code == .cancelled { return }
        // The background service itself failed, not the podcast's server: download the normal way.
        let isServiceProblem = code == nil || code == .unknown || code == .backgroundSessionWasDisconnected
            || code == .backgroundSessionInUseByAnotherProcess
        if session.configuration.identifier != nil, isServiceProblem, let request = task.originalRequest {
            Task { @MainActor in self.startPlainly(label, request) }
            return
        }
        let message = Problem.text(for: error, doing: "download this episode")
        Task { @MainActor in self.failed(label.episodeID, message) }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            Downloads.backgroundEventsDone?()
            Downloads.backgroundEventsDone = nil
        }
    }
}

/// Plain words for network problems.
enum Problem {
    static func text(for error: Error, doing what: String) -> String {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .dataNotAllowed:
            return "You're offline. Connect to the internet and try again."
        case .timedOut, .networkConnectionLost:
            return "The connection dropped. Try again."
        case .cannotFindHost, .cannotConnectToHost, .badServerResponse, .fileDoesNotExist:
            return "The podcast's server isn't answering. Try again later."
        default:
            return "Couldn't \(what). Try again."
        }
    }
}
