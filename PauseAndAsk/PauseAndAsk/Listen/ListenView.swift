import SwiftUI
import PauseAndAskKit

/// Search, the episodes on the go, and the shows opened lately.
struct ListenView: View {
    @Environment(AppModel.self) private var model
    @State private var query = Screenshots.searchText
    @State private var results: [Show] = Screenshots.searchResults
    @State private var searching = false
    @State private var problem: String?
    /// The words the results are for.
    @State private var searched = Screenshots.searchResults.isEmpty ? "" : Screenshots.searchText

    private var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            if words.isEmpty {
                home
            } else {
                searchResults
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .overlay { if words.isEmpty && isNew { welcome } }
        .navigationTitle("Listen")
        .searchable(text: $query, prompt: "Search podcasts")
        .autocorrectionDisabled()
        .task(id: words) { await search() }
    }

    private var isNew: Bool {
        model.library.recentEpisodes.isEmpty && model.library.shows.isEmpty
    }

    private var welcome: some View {
        ContentUnavailableView {
            Label("Find a podcast", systemImage: "headphones")
        } description: {
            Text("Search for a show above and pick an episode. While you listen, mark the good parts, or pause and ask a question.")
        }
    }

    // MARK: - Home

    @ViewBuilder private var home: some View {
        let recent = model.library.recentEpisodes
        if !recent.isEmpty {
            Section {
                ForEach(recent, id: \.episode.id) { saved in
                    RecentRow(saved: saved)
                        .swipeActions {
                            Button("Remove", systemImage: "trash", role: .destructive) { model.remove(saved.episode) }
                        }
                }
            } header: {
                SectionTitle("Keep listening")
            }
            .plainRow()
        }
        if !model.library.shows.isEmpty {
            Section {
                ForEach(model.library.shows) { show in
                    NavigationLink(value: show) { ShowRow(show: show) }
                        .swipeActions {
                            Button("Remove", systemImage: "trash", role: .destructive) { model.removeShow(show) }
                        }
                }
            } header: {
                SectionTitle("Shows you opened")
            }
            .plainRow()
        }
    }

    // MARK: - Search

    @ViewBuilder private var searchResults: some View {
        Group {
            if let problem {
                VStack(alignment: .leading, spacing: 10) {
                    Text(problem).foregroundStyle(Theme.ink)
                    Button("Try again") { Task { await search(force: true) } }
                        .buttonStyle(.bordered)
                }
                .padding(.vertical, 8)
            } else if results.isEmpty, searching || searched != words {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Searching…").foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 8)
            } else if results.isEmpty {
                Text("No podcasts found for “\(words)”. Check the spelling, or try fewer words.")
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 8)
            } else {
                ForEach(results) { show in
                    NavigationLink(value: show) { ShowRow(show: show) }
                }
            }
        }
        .plainRow()
    }

    private func search(force: Bool = false) async {
        guard !words.isEmpty else {
            results = []
            problem = nil
            searched = ""
            return
        }
        guard force || words != searched else {
            searching = false
            return
        }
        // Wait for a pause in the typing. Apple allows about 20 searches a minute.
        if !force { try? await Task.sleep(for: .milliseconds(450)) }
        guard !Task.isCancelled else { return }
        searching = true
        problem = nil
        let wanted = words
        do {
            let found = try await Web.search(wanted)
            guard !Task.isCancelled, wanted == words else { return }
            results = found
        } catch {
            guard !Task.isCancelled, wanted == words else { return }
            results = []
            problem = Problem.text(for: error, doing: "search")
        }
        searched = wanted
        searching = false
    }
}

struct SectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Theme.ink)
            .textCase(nil)
    }
}

extension View {
    /// List rows that sit right on the paper.
    func plainRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparatorTint(Theme.line)
    }
}

struct ShowRow: View {
    let show: Show

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: show.artworkURL, title: show.title, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(show.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                if !show.author.isEmpty {
                    Text(show.author)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

/// An episode on the go, with how far along it is.
struct RecentRow: View {
    @Environment(AppModel.self) private var model
    let saved: SavedEpisode

    private var status: String {
        let episode = saved.episode
        switch model.downloads.states[episode.id] {
        case .running(let fraction):
            return "Downloading" + (fraction.map { " \(Int($0 * 100))%" } ?? "…")
        case .failed:
            return "Download stopped. Tap to try again."
        case nil:
            break
        }
        if saved.finished { return "Finished" }
        guard let total = saved.totalLength else { return saved.position > 0 ? "At \(Times.string(saved.position))" : "" }
        return saved.position > 0 ? Times.length(total - saved.position) + " left" : Times.length(total)
    }

    var body: some View {
        Button {
            model.play(saved.episode)
            model.playerOpen = true
        } label: {
            HStack(spacing: 12) {
                Artwork(url: saved.episode.artworkURL, title: saved.episode.showTitle, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(saved.episode.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Text(saved.episode.showTitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        if let progress = saved.progress, saved.position > 0 {
                            ProgressView(value: progress)
                                .tint(Theme.ink)
                                .frame(width: 64)
                                .accessibilityHidden(true)
                        }
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityHint("Plays the episode")
    }
}
