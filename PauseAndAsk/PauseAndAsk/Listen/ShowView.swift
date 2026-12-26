import SwiftUI
import PauseAndAskKit

/// A show and its episodes.
struct ShowView: View {
    @Environment(AppModel.self) private var model
    let show: Show

    @State private var feed: Feed?
    @State private var problem: String?
    @State private var showsAll = false

    private var details: Show { feed?.show ?? show }

    var body: some View {
        List {
            header
                .plainRow()
                .listRowSeparator(.hidden)
            if let feed {
                Section {
                    ForEach(feed.episodes) { EpisodeRow(episode: $0) }
                } header: {
                    SectionTitle(feed.episodes.count == 1 ? "1 episode" : "\(feed.episodes.count) episodes")
                }
                .plainRow()
            } else if let problem {
                VStack(alignment: .leading, spacing: 10) {
                    Text(problem).foregroundStyle(Theme.ink)
                    Button("Try again") { Task { await load() } }
                        .buttonStyle(.bordered)
                }
                .plainRow()
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Getting episodes…").foregroundStyle(Theme.muted)
                }
                .plainRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(details.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if feed == nil { await load() } }
        .refreshable { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Artwork(url: show.artworkURL ?? details.artworkURL, title: details.title, size: 104)
                VStack(alignment: .leading, spacing: 5) {
                    Text(details.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    if !details.author.isEmpty {
                        Text(details.author)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            if !details.summary.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(details.summary)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(showsAll ? nil : 3)
                    if details.summary.count > 140 {
                        Button(showsAll ? "Show less" : "Show more") { showsAll.toggle() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ask)
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func load() async {
        problem = nil
        if let sample = Screenshots.feed(for: show) {
            feed = sample
            return
        }
        do {
            let found = try await Web.feed(for: show)
            feed = found
            model.opened(found.show)
        } catch is FeedError {
            problem = "This podcast has no episodes the app can play."
        } catch {
            // Pull to refresh can fail while the old list is still good.
            if feed == nil, !Task.isCancelled { problem = Problem.text(for: error, doing: "get the episodes") }
        }
    }
}

struct EpisodeRow: View {
    @Environment(AppModel.self) private var model
    let episode: Episode

    private var detail: String {
        var parts: [String] = []
        if let published = episode.published { parts.append(published.formatted(date: .abbreviated, time: .omitted)) }
        if let duration = episode.duration { parts.append(Times.length(duration)) }
        if let saved = model.library.saved(episode.id) {
            if saved.finished {
                parts.append("Finished")
            } else if saved.position > 0 {
                parts.append("At \(Times.string(saved.position))")
            }
        }
        return parts.joined(separator: " · ")
    }

    private var symbol: String {
        if model.current?.id == episode.id, model.player.isPlaying { return "waveform" }
        return model.downloads.has(episode) ? "play.fill" : "arrow.down"
    }

    var body: some View {
        Button {
            model.play(episode)
            model.playerOpen = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(episode.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                    if !episode.summary.isEmpty {
                        Text(episode.summary.replacingOccurrences(of: "\n", with: " "))
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: symbol)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 36, height: 36)
                    .background(Theme.sunk, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(model.downloads.has(episode) ? "Plays the episode" : "Downloads and plays the episode")
    }
}
