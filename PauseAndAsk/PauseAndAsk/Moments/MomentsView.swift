import SwiftUI
import PauseAndAskKit

/// Everything saved, by episode. Tap one to hear it again.
struct MomentsView: View {
    @Environment(AppModel.self) private var model
    @State private var kind: Moment.Kind?
    @State private var noteDraft: NoteDraft?
    @State private var asking: AskSession?

    var body: some View {
        let groups = model.library.momentGroups(kind: kind)
        List {
            if !model.library.moments.isEmpty {
                Picker("Show", selection: $kind) {
                    Text("All").tag(Moment.Kind?.none)
                    ForEach(Moment.Kind.allCases, id: \.self) { Text($0.plural).tag(Moment.Kind?.some($0)) }
                }
                .pickerStyle(.segmented)
                .plainRow()
                .listRowSeparator(.hidden)
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.moments) { row($0, in: group.episode) }
                } header: {
                    header(group.episode)
                }
                .plainRow()
            }
            if groups.isEmpty, let kind, !model.library.moments.isEmpty {
                Text("Nothing here yet. Tap \(kind == .question ? "Pause & ask" : kind.name) while you listen.")
                    .foregroundStyle(Theme.muted)
                    .plainRow()
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .overlay {
            if model.library.moments.isEmpty {
                ContentUnavailableView {
                    Label("No moments yet", systemImage: "bookmark")
                } description: {
                    Text("While you listen, tap Interesting, Note, or Pause & ask. Each one is saved here with its spot in the episode.")
                }
            }
        }
        .navigationTitle("My Moments")
        .sheet(item: $noteDraft) { NoteSheet(draft: $0) }
        .sheet(item: $asking) { AskView(session: $0) }
    }

    private func header(_ episode: Episode) -> some View {
        HStack(spacing: 10) {
            Artwork(url: episode.artworkURL, title: episode.showTitle, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(episode.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(episode.showTitle)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .textCase(nil)
        .padding(.vertical, 4)
    }

    private func row(_ moment: Moment, in episode: Episode) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                model.jump(to: moment)
            } label: {
                MomentSummary(moment: moment)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Plays from here")
            if let answer = moment.answer {
                ExpandableAnswer(text: answer)
            } else if moment.kind == .question, Answerer.readiness == .ready, model.downloads.has(episode) {
                Button("Get an answer") {
                    model.player.pause()
                    let session = AskSession(model: model, episode: episode, time: moment.time)
                    session.start()
                    session.retry(moment)
                    asking = session
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 2)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { model.removeMoment(moment.id) }
            if moment.kind == .note {
                Button("Edit", systemImage: "pencil") {
                    noteDraft = NoteDraft(episode: episode, time: moment.time, existing: moment)
                }
                .tint(Theme.noteFill)
            }
        }
    }
}

/// A moment in one row: what kind, when, and the words.
struct MomentSummary: View {
    let moment: Moment

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            KindBadge(kind: moment.kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.text.isEmpty ? moment.kind.name : moment.text)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Text(Times.string(moment.time))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: "play.fill")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .padding(.top, 9)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct ExpandableAnswer: View {
    let text: String
    @State private var isOpen = false

    var body: some View {
        Button {
            withAnimation(.snappy) { isOpen.toggle() }
        } label: {
            AnswerCard(text: text, lineLimit: isOpen ? nil : 3)
        }
        .buttonStyle(.plain)
        .accessibilityHint(isOpen ? "Shows less" : "Shows the whole answer")
    }
}
