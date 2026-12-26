import SwiftUI
import PauseAndAskKit

/// The full player: the show, the three things you can do to it, and what's been saved so far.
struct PlayerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var asking: AskSession?
    @State private var noteDraft: NoteDraft?
    @State private var saved: Moment?
    @State private var resumeAfterAsking = false

    var body: some View {
        NavigationStack {
            Group {
                if let episode = model.current {
                    content(episode)
                } else {
                    ContentUnavailableView("Nothing playing", systemImage: "headphones")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "chevron.down") { dismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(item: $asking, onDismiss: finishedAsking) { AskView(session: $0) }
        .sheet(item: $noteDraft) { NoteSheet(draft: $0) }
        .onAppear { openForScreenshot() }
    }

    private func content(_ episode: Episode) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                Artwork(url: episode.artworkURL, title: episode.showTitle, size: 208)
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)

                VStack(spacing: 4) {
                    Text(episode.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    Text(episode.showTitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }

                if model.player.isLoaded {
                    if let problem = model.player.problem {
                        Text(problem).foregroundStyle(Theme.ink)
                    } else {
                        Timeline(player: model.player, moments: model.library.moments(in: episode.id))
                        transport
                    }
                } else {
                    DownloadStatus(episode: episode)
                }

                actions(episode)
                momentList(episode)
                about(episode)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 30)
        }
    }

    // MARK: - Controls

    private var transport: some View {
        HStack(spacing: 34) {
            Button { model.player.skip(-Player.backStep) } label: {
                Image(systemName: "gobackward.15").font(.title).frame(width: 56, height: 56)
            }
            .accessibilityLabel("Back 15 seconds")
            Button { model.player.togglePlay() } label: {
                Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 72, height: 72)
                    .background(Theme.ink, in: Circle())
            }
            .accessibilityLabel(model.player.isPlaying ? "Pause" : "Play")
            Button { model.player.skip(Player.forwardStep) } label: {
                Image(systemName: "goforward.30").font(.title).frame(width: 56, height: 56)
            }
            .accessibilityLabel("Forward 30 seconds")
        }
        .foregroundStyle(Theme.ink)
        .buttonStyle(.plain)
    }

    private func actions(_ episode: Episode) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ActionButton(title: "Interesting", symbol: "star.fill", ink: Theme.interesting, fill: Theme.interestingSoft) {
                    let moment = model.addMoment(.interesting, in: episode, at: model.player.time)
                    withAnimation(.snappy) { saved = moment }
                }
                .sensoryFeedback(.success, trigger: saved?.id) { _, new in new != nil }
                ActionButton(title: "Note", symbol: "square.and.pencil", ink: Theme.note, fill: Theme.noteSoft) {
                    noteDraft = NoteDraft(episode: episode, time: model.player.time)
                }
            }
            ActionButton(title: "Pause & ask", symbol: "questionmark.bubble.fill", ink: .white, fill: Theme.askFill) {
                ask(episode)
            }
            if let saved {
                HStack {
                    Text("Saved at \(Times.string(saved.time))")
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Undo") {
                        model.removeMoment(saved.id)
                        withAnimation(.snappy) { self.saved = nil }
                    }
                    .fontWeight(.semibold)
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .transition(.opacity)
                .task(id: saved.id) {
                    guard !Screenshots.isActive else { return }
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.snappy) { self.saved = nil }
                }
            }
        }
        .disabled(!model.player.isLoaded || model.player.problem != nil)
        .opacity(model.player.isLoaded && model.player.problem == nil ? 1 : 0.45)
    }

    private func ask(_ episode: Episode) {
        resumeAfterAsking = model.player.isPlaying
        model.player.pause()
        asking = AskSession(model: model, episode: episode, time: model.player.time)
    }

    private func finishedAsking() {
        if resumeAfterAsking { model.player.play() }
        resumeAfterAsking = false
    }

    // MARK: - Below the controls

    @ViewBuilder private func momentList(_ episode: Episode) -> some View {
        let moments = model.library.moments(in: episode.id)
        if !moments.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle("Your moments")
                    .padding(.bottom, 6)
                ForEach(moments) { moment in
                    Button {
                        model.play(episode, at: moment.replayTime)
                    } label: {
                        MomentSummary(moment: moment)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Plays from here")
                    if moment.id != moments.last?.id { Divider().overlay(Theme.line) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
    }

    @ViewBuilder private func about(_ episode: Episode) -> some View {
        if !episode.summary.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("About this episode")
                Text(episode.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
    }

    private func openForScreenshot() {
        guard Screenshots.isActive, let episode = model.current else { return }
        asking = Screenshots.askSession(model, episode)
        noteDraft = Screenshots.noteDraft(episode, time: model.player.time)
        if Screenshots.screen == "saved" { saved = model.library.moments(in: episode.id).last }
    }
}

private struct ActionButton: View {
    let title: String
    let symbol: String
    let ink: Color
    let fill: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(fill, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// How the download is going, where the controls will be.
private struct DownloadStatus: View {
    @Environment(AppModel.self) private var model
    let episode: Episode

    var body: some View {
        VStack(spacing: 10) {
            switch model.downloads.states[episode.id] {
            case .running(let fraction):
                if let fraction {
                    ProgressView(value: fraction).tint(Theme.ink)
                } else {
                    ProgressView()
                }
                Text(fraction.map { "Downloading, \(Int($0 * 100))%. It plays by itself when it's ready." } ?? "Starting the download…")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
            case .failed(let message):
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                Button("Try again") { model.retryDownload() }
                    .buttonStyle(.bordered)
            case nil:
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, minHeight: 110)
    }
}
