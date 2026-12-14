import SwiftUI
import MutualKit

/// The simple home screen for people who were invited to a group: only the
/// decks the group's admin opened to them, each one tap away from swiping.
struct PlayerHome: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    let group: SwipeGroup

    var body: some View {
        let decks = store.decks(in: group.id).filter { $0.activeRound != nil }
        VStack(alignment: .leading, spacing: 12) {
            if session.previewAsPlayer && group.isOwned {
                HStack(spacing: 10) {
                    Image(systemName: "eye")
                        .foregroundStyle(Theme.accent)
                    Text("You’re seeing what players see.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 6)
                    Button("Back to admin") { session.previewAsPlayer = false }
                        .buttonStyle(.mutual(.quiet))
                        .controlSize(.small)
                }
                .padding(12)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.top, 8)
            }

            if store.sortedGroups.count > 1 {
                GroupSwitcher(current: group)
                    .padding(.top, 8)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Your decks")
                    .font(Theme.display(26, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(decks.isEmpty ? "In “\(group.name)”" : "Tap one to start swiping.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.top, 12)

            if decks.isEmpty {
                VStack(spacing: 8) {
                    BrandMark().scaleEffect(1.5).padding(.bottom, 6)
                    Text("Nothing to swipe right now")
                        .font(Theme.display(20, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("When someone opens a deck to “\(group.name)”, it shows up here. Pull down to check again.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 28)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            } else {
                VStack(spacing: 12) {
                    ForEach(decks) { deck in
                        NavigationLink(value: deck.id) {
                            PlayerDeckTile(deck: deck)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 32)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
    }
}

private struct PlayerDeckTile: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    let deck: Deck

    var body: some View {
        let me = session.me(in: deck.groupID, store: store)
        let state = store.liveState(of: deck.id, me: me, vetting: false)
        let left = state.queue.count
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.cardColor(deck.id))
                .frame(width: 52, height: 70)
                .overlay(
                    Text(CardText.initial(deck.title))
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(.white)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(deck.title)
                    .font(Theme.display(21, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Text(deck.roundQuestion ?? Rounds.defaultQuestion)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                if me == nil || left > 0 {
                    Pill(text: me == nil ? "\(state.cards.count) cards" : "\(left) left for you",
                         tint: Theme.accent, background: Theme.accentSoft)
                } else {
                    Pill(text: "You’re done", tint: Vote.like.color, background: Vote.like.soft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line))
        .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
