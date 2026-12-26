import SwiftUI
import PauseAndAskKit

/// What's on, just above the tab bar. Tap it for the full player.
struct MiniPlayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let episode = model.current {
            HStack(spacing: 4) {
                Button {
                    model.playerOpen = true
                } label: {
                    HStack(spacing: 10) {
                        Artwork(url: episode.artworkURL, title: episode.showTitle, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(episode.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text(detail(episode))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the player")

                if model.player.isLoaded {
                    Button {
                        model.player.togglePlay()
                    } label: {
                        Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.player.isPlaying ? "Pause" : "Play")
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
        }
    }

    private func detail(_ episode: Episode) -> String {
        switch model.downloads.states[episode.id] {
        case .running(let fraction):
            return "Downloading" + (fraction.map { " \(Int($0 * 100))%" } ?? "…")
        case .failed:
            return "Download stopped"
        case nil:
            return episode.showTitle
        }
    }
}
