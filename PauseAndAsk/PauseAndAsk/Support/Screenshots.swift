import AVFoundation
import Foundation
import os
import PauseAndAskKit

/// The cloud build launches the app with `-screenshots <screen>` to photograph each screen with
/// made-up shows. The Simulator has no speech or language model, so those answers are samples too.
/// The screens that start with "live" use the real internet instead: they check that searching,
/// reading a feed, downloading and playing really work. Nothing here runs in normal use, and
/// nothing is saved to the library.
@MainActor
enum Screenshots {
    nonisolated static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshots"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }()

    nonisolated static var isActive: Bool { screen != nil }

    nonisolated static var isLive: Bool { screen?.hasPrefix("live") == true }

    nonisolated static var readiness: Answerer.Readiness? {
        guard isActive else { return nil }
        return screen == "asknoai" ? .turnedOff : .ready
    }

    static var searchText: String {
        switch screen {
        case "search": return "porch"
        case "livesearch": return "history"
        default: return ""
        }
    }

    static var searchResults: [Show] {
        screen == "search" ? shows : []
    }

    static var typedQuestion: String {
        screen == "ask" ? "Would you build a porch onto an older house?" : ""
    }

    static func feed(for show: Show) -> Feed? {
        guard isActive, !isLive else { return nil }
        return Feed(show: show, episodes: episodes)
    }

    // MARK: - Sample shows

    private static func link(_ path: String) -> URL { URL(string: "https://example.com/\(path)")! }

    private static let shows = [
        Show(feedURL: link("porch"), title: "Porch & Parcel", author: "Dana Reyes and Omar Lind",
             summary: "Two neighbors, one an architect and one a mail carrier, talk about how streets shape the people who live on them. New walks every Tuesday.",
             language: "en-us"),
        Show(feedURL: link("tide"), title: "Tide Tables", author: "Harbor Radio Club"),
        Show(feedURL: link("bread"), title: "Slow Rise", author: "June Okafor"),
        Show(feedURL: link("night"), title: "Night Shift Science", author: "Wren Castillo"),
    ]

    private static func day(_ text: String) -> Date {
        (try? Date(text + "T12:00:00Z", strategy: .iso8601)) ?? Date(timeIntervalSince1970: 0)
    }

    private static let episodes: [Episode] = [
        Episode(id: "porch|1", showID: shows[0].id, showTitle: shows[0].title, showAuthor: shows[0].author,
                title: "Why front porches came back", published: day("2026-12-15"), duration: 2905, audioURL: link("1.mp3"),
                summary: "Air conditioning emptied the porch. Dana and Omar walk one street to find out what filled it again.",
                people: ["Dana Reyes", "Omar Lind"], language: "en-us"),
        Episode(id: "porch|2", showID: shows[0].id, showTitle: shows[0].title, showAuthor: shows[0].author,
                title: "The case for narrow streets", published: day("2026-12-08"), duration: 2510, audioURL: link("2.mp3"),
                summary: "Ten feet of pavement changes how fast people drive, and how often they wave."),
        Episode(id: "porch|3", showID: shows[0].id, showTitle: shows[0].title, showAuthor: shows[0].author,
                title: "Mailboxes, ranked", published: day("2026-12-01"), duration: 1840, audioURL: link("3.mp3"),
                summary: "Omar has opinions. A lot of them. Some involve magnets."),
        Episode(id: "porch|4", showID: shows[0].id, showTitle: shows[0].title, showAuthor: shows[0].author,
                title: "What a cul-de-sac is good at", published: day("2026-11-24"), duration: 3120, audioURL: link("4.mp3"),
                summary: "Street hockey, mostly. But also something planners keep forgetting."),
    ]

    private static let question = "Would you build a porch onto an older house?"
    private static let answer = """
        Honestly, we'd start smaller. We just spent ten minutes on how a porch only works when people are out walking past it, \
        so first look at your street. If there's foot traffic, even four steps and a bench does most of the job.

        If you do build, keep it close to the sidewalk and deep enough for a chair. A shallow porch is a hallway with weather.
        """

    static func makeModel() -> AppModel {
        guard !isLive, screen != "welcome", screen != "empty" else { return AppModel(sample: Library()) }
        var library = Library(shows: [shows[2], shows[1], shows[0]])
        let bread = Episode(id: "bread|1", showID: shows[2].id, showTitle: shows[2].title, title: "Your oven is lying to you",
                            published: day("2026-12-10"), duration: 2100, audioURL: link("b.mp3"))
        library.played(bread, at: day("2026-12-18"))
        library.setPosition(1260, length: 2100, for: bread.id)
        library.played(episodes[0], at: day("2026-12-20"))
        library.setPosition(1694, length: 2905, for: episodes[0].id)
        library.add(Moment(episodeID: bread.id, kind: .note, time: 740, created: day("2026-12-18"),
                           text: "Buy an oven thermometer before the next loaf."))
        library.add(Moment(episodeID: episodes[0].id, kind: .interesting, time: 612, created: day("2026-12-20")))
        library.add(Moment(episodeID: episodes[0].id, kind: .note, time: 1105, created: day("2026-12-20"),
                           text: "Look up the porch rule in our neighborhood covenants."))
        library.add(Moment(episodeID: episodes[0].id, kind: .question, time: 1480, created: day("2026-12-20"),
                           text: question, answer: answer))
        library.add(Moment(episodeID: episodes[0].id, kind: .interesting, time: 1690, created: day("2026-12-20")))
        return AppModel(sample: library)
    }

    /// Opens the screen to photograph.
    static func prepare(_ model: AppModel) async {
        guard let screen else { return }
        if isLive {
            await runLive(screen, model)
            return
        }
        guard screen != "welcome", screen != "empty" else {
            if screen == "empty" { model.tab = .moments }
            return
        }
        model.showForScreenshot(episodes[0], time: 1694, playing: screen != "ask" && screen != "answer")
        switch screen {
        case "show":
            model.listenPath = [shows[0]]
        case "moments":
            model.tab = .moments
        case "player", "saved", "note", "ask", "answer", "asknoai":
            model.playerOpen = true
        case "downloading":
            model.showDownloadForScreenshot(episodes[1])
            model.playerOpen = true
        default:
            break
        }
    }

    static func askSession(_ model: AppModel, _ episode: Episode) -> AskSession? {
        guard let screen, ["ask", "answer", "asknoai"].contains(screen) else { return nil }
        let session = AskSession(model: model, episode: episode, time: 1694)
        let asked = model.library.moments.filter { $0.kind == .question }.map(\.id)
        session.showForScreenshot(asked: screen == "answer" ? asked : [], preparation: .ready)
        return session
    }

    static func noteDraft(_ episode: Episode, time: Double) -> NoteDraft? {
        guard screen == "note" else { return nil }
        return NoteDraft(episode: episode, time: time, text: "Ask the neighbors about a shared bench.")
    }

    // MARK: - Checks against the real internet

    private static let log = Logger(subsystem: "com.steveburlison.pauseandask", category: "live")

    /// The Simulator can't turn speech into text, but it can check the step before: reading a
    /// minute from the middle of a real file and converting it for the speech model.
    private static func checkAudio(_ file: URL, length: Double) {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true) else { return }
        let span = TimeSpan(start: min(40, length / 2), end: min(100, length))
        let began = Date()
        do {
            let buffers = try PhoneTranscriber.read(file, span: span, as: format)
            let frames = buffers.reduce(0) { $0 + Int($1.frameLength) }
            var loudest = 0
            for buffer in buffers {
                guard let samples = buffer.int16ChannelData?[0] else { continue }
                for index in 0..<Int(buffer.frameLength) { loudest = max(loudest, abs(Int(samples[index]))) }
            }
            log.notice("LIVE audio wanted \(span.length)s got \(Double(frames) / 16_000)s loudest \(loudest) took \(Date().timeIntervalSince(began))s")
        } catch {
            log.error("LIVE audio failed: \(String(describing: error), privacy: .public)")
        }
    }

    private static func runLive(_ screen: String, _ model: AppModel) async {
        guard screen != "livesearch" else { return }
        do {
            let found = try await Web.search("history")
            log.notice("LIVE search found \(found.count) shows")
            var opened: Feed?
            for show in found.prefix(5) where opened == nil {
                opened = try? await Web.feed(for: show)
            }
            guard let feed = opened else {
                log.error("LIVE no feed could be read")
                return
            }
            log.notice("LIVE feed has \(feed.episodes.count) episodes, author \(feed.show.author, privacy: .public)")
            if screen == "liveshow" {
                model.listenPath = [feed.show]
                return
            }
            // The shortest of the newest ones, to keep the download small.
            let timed = feed.episodes.prefix(25).filter { ($0.duration ?? 0) > 60 }
            guard let episode = timed.min(by: { ($0.duration ?? 0) < ($1.duration ?? 0) }) ?? feed.episodes.first else { return }
            model.play(episode, at: 30)
            model.playerOpen = true
            var checkedAudio = false
            for second in 1...60 {
                try await Task.sleep(for: .seconds(1))
                if model.player.duration > 0, !checkedAudio {
                    checkedAudio = true
                    checkAudio(model.downloads.fileURL(for: episode), length: model.player.duration)
                    model.player.skip(Player.forwardStep)
                }
                log.notice("LIVE \(second)s loaded \(model.player.isLoaded) playing \(model.player.isPlaying) time \(model.player.time) of \(model.player.duration) state \(String(describing: model.downloads.states[episode.id]), privacy: .public) problem \(model.player.problem ?? "none", privacy: .public)")
            }
        } catch {
            log.error("LIVE failed: \(String(describing: error), privacy: .public)")
        }
    }
}
