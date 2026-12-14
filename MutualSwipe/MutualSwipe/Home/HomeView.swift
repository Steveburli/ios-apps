import SwiftUI
import CloudKit
import MutualKit

struct HomeView: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session

    var body: some View {
        let group = session.group(in: store)
        let canWrite = group.map { store.canWrite($0.id) } ?? true
        ScrollView {
            if session.isPlayer(in: group), let group {
                PlayerHome(group: group)
            } else {
                adminHome(group: group, canWrite: canWrite)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .refreshable { await store.refresh() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    BrandMark()
                    Text("Mutual")
                        .font(Theme.display(24))
                        .foregroundStyle(Theme.ink)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Mutual")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    session.sheet = .groups
                } label: {
                    Image(systemName: "person.2")
                }
                .accessibilityLabel("People and groups")
                if let group {
                    WhoButton(groupID: group.id)
                }
            }
        }
    }

    @ViewBuilder
    private func adminHome(group: SwipeGroup?, canWrite: Bool) -> some View {
            VStack(alignment: .leading, spacing: 12) {
                if store.sortedGroups.count > 1, let group {
                    GroupSwitcher(current: group)
                        .padding(.top, 8)
                }

                if store.accountStatus == .noAccount || store.accountStatus == .restricted {
                    Text("You’re not signed in to iCloud, so decks stay on this phone. You can still pass the phone around. Sign in to iCloud in Settings to swipe together on separate phones.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.sunk, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                PlanHero(enabled: canWrite)
                    .padding(.top, 8)

                SectionTitle("Ready-made decks", detail: "Places around Indianapolis. Tap one to look through it.")
                    .padding(.top, 12)
                ReadyMadeStrip()

                SectionTitle("Your decks", detail: group.map { "In “\($0.name)”" })
                    .padding(.top, 12)
                CategoryTabs()
                decks(in: group)

                Button {
                    session.newDeckKind = session.homeCategory.defaultKind
                    session.sheet = .newDeck
                } label: {
                    Label("Make your own deck", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .disabled(!canWrite)

                HowItWorks()
                    .padding(.top, 20)

                if let group, group.isOwned {
                    Button {
                        session.previewAsPlayer = true
                    } label: {
                        Label("Preview as a player", systemImage: "eye")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .accessibilityHint("Shows the simple view the people you invite see. You can also hand your phone to someone in it.")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func decks(in group: SwipeGroup?) -> some View {
        let all = group.map { store.decks(in: $0.id) } ?? []
        let category = session.homeCategory
        let decks = all.filter { category.contains($0.kind) }
        if decks.isEmpty && !all.isEmpty {
            EmptyCategory(category: category)
        } else if decks.isEmpty {
            VStack(spacing: 6) {
                Text("No decks yet")
                    .font(Theme.display(20, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("Pick a ready-made deck above, or make your own for dinners, movies, trips or anything else you’re deciding together.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.vertical, 22)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                ForEach(decks) { deck in
                    NavigationLink(value: deck.id) {
                        DeckTile(deck: deck)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if store.canWrite(deck.groupID) {
                            Menu {
                                ForEach(DeckCategory.allCases.filter { $0 != .all }) { tab in
                                    Button {
                                        if let kind = tab.defaultKind { store.setKind(kind, deck: deck.id) }
                                        session.show("“\(deck.title)” moved to \(tab.label)")
                                    } label: {
                                        if DeckCategory.of(deck.kind) == tab {
                                            Label(tab.label, systemImage: "checkmark")
                                        } else {
                                            Label(tab.label, systemImage: tab.symbol)
                                        }
                                    }
                                }
                            } label: {
                                Label("Move to a tab", systemImage: "folder")
                            }
                        }
                    }
                }
            }
        }
    }
}

struct GroupSwitcher: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    let current: SwipeGroup

    var body: some View {
        Menu {
            ForEach(store.sortedGroups) { group in
                Button {
                    session.currentGroupID = group.id
                } label: {
                    if group.id == current.id {
                        Label(group.name, systemImage: "checkmark")
                    } else {
                        Text(group.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("GROUP").font(.caption.weight(.bold)).tracking(1).foregroundStyle(Theme.muted)
                Text(current.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line))
        }
        .accessibilityLabel("Group: \(current.name)")
    }
}

/// "Swiping as …": who's using this phone right now.
struct WhoButton: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    let groupID: String

    var body: some View {
        let me = session.me(in: groupID, store: store).flatMap { store.players[$0] }
        Button {
            session.sheet = .player(groupID)
        } label: {
            if let me {
                HStack(spacing: 8) {
                    PlayerDot(player: me)
                    Text(me.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(Theme.ink)
                }
                .padding(.leading, 4)
                .padding(.trailing, 12)
                .padding(.vertical, 4)
                .background(Theme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
            } else {
                Text("Who’s swiping?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(Capsule().strokeBorder(Theme.accent))
            }
        }
        .accessibilityLabel(me.map { "Swiping as \($0.name). Switch person" } ?? "Who’s swiping? Choose your name")
    }
}

private struct DeckTile: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    let deck: Deck

    var body: some View {
        let me = session.me(in: deck.groupID, store: store)
        let state = store.state(of: deck.id, me: me)
        let total = state.cards.count
        let swipers = state.activeParticipants
        HStack(spacing: 16) {
            ZStack {
                ForEach(Array(state.cards.prefix(3).enumerated()), id: \.offset) { index, card in
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.cardColor(card.id))
                        .frame(width: 54, height: 74)
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                        .rotationEffect(.degrees([-11, -2, 8][index]), anchor: .bottom)
                        .offset(x: [-3, 0, 3][index])
                }
                if state.cards.isEmpty {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.sunk).frame(width: 54, height: 74)
                }
            }
            .frame(width: 62, height: 80)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(deck.kind.plural.uppercased()) · \(total) CARD\(total == 1 ? "" : "S")")
                    .font(.caption.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Theme.muted)
                Text(deck.title)
                    .font(Theme.display(21, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                if !deck.blurb.isEmpty {
                    Text(deck.blurb)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                }
                FlowLayout(spacing: 6) {
                    if deck.activeRound != nil {
                        Pill(text: "Round going", tint: Theme.accentInk, background: Theme.accent)
                    }
                    if total > 0 {
                        let vetting = store.vetting(of: deck.id)
                        let names = vetting.vetted.compactMap { store.players[$0]?.name }
                        Pill(text: (names.isEmpty ? "Not vetted yet" : "Vetted by \(names.joined(separator: ", "))")
                             + " · \(Vetting.percent(vetting.group))",
                             tint: names.isEmpty ? Theme.ink : Vote.like.color,
                             background: names.isEmpty ? Theme.sunk : Vote.like.soft)
                    }
                    if state.matchCount > 0 {
                        Pill(text: "\(state.matchCount) match\(state.matchCount == 1 ? "" : "es")", tint: Theme.accent, background: Theme.accentSoft)
                    }
                    if me != nil && total > 0 {
                        if state.queue.isEmpty {
                            Pill(text: "You’re done", tint: Vote.like.color, background: Vote.like.soft)
                        } else {
                            Pill(text: "\(state.queue.count) left for you")
                        }
                    }
                    if let last = deck.decidedCards.last.flatMap({ store.cards[$0] }) {
                        Pill(text: "Decided: \(last.title)", tint: Vote.like.color, background: Vote.like.soft)
                    }
                    if !swipers.isEmpty {
                        HStack(spacing: -5) {
                            ForEach(swipers, id: \.self) { id in
                                PlayerDot(player: store.players[id], size: 22)
                                    .overlay(Circle().stroke(Theme.surface, lineWidth: 2))
                            }
                        }
                        .padding(.leading, 5)
                    }
                }
                .padding(.top, 7)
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

/// The one big choice on the home screen: start the guided journey.
private struct PlanHero: View {
    @Environment(Session.self) private var session
    let enabled: Bool

    var body: some View {
        Button {
            session.sheet = .journey
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Plan something new")
                        .font(Theme.display(26))
                        .foregroundStyle(.white)
                    Text("Answer a few questions, swipe on ideas, then swipe on real places together.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 48, height: 48)
                    .background(.white, in: Circle())
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .shadow(color: Theme.accent.opacity(0.28), radius: 16, y: 8)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts a few quick questions that build a deck for your group")
    }
}

/// A section heading on the home screen, with an optional line under it.
private struct SectionTitle: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.display(22, weight: .bold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}

/// The built-in Indianapolis decks, side by side. Tapping one opens its
/// preview, where you pick the cards and make your own copy.
private struct ReadyMadeStrip: View {
    @Environment(Session.self) private var session

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Starter.decks) { deck in
                    Button {
                        session.sheet = .starter(deck.id)
                    } label: {
                        ReadyMadeTile(deck: deck)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -16)
    }
}

private struct ReadyMadeTile: View {
    let deck: StarterDeck

    var body: some View {
        let photo = deck.cards.lazy.compactMap { StarterPhoto.image(named: $0.photoName) }.first
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Theme.cardColor(deck.id)
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(CardText.initial(deck.title))
                        .font(.system(size: 44, weight: .heavy))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(width: 210, height: 120)
            .clipped()
            VStack(alignment: .leading, spacing: 3) {
                Text("\(deck.kind.plural.uppercased()) · \(deck.cards.count) CARDS")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.muted)
                Text(deck.title)
                    .font(Theme.display(17, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(deck.blurb)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(12)
        }
        .frame(width: 210, alignment: .leading)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line))
        .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Look through this deck and make your own copy")
    }
}

/// The swipe moves and what the results mean, folded away until someone asks.
private struct HowItWorks: View {
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                    move(.love, "Swipe up · super like")
                    move(.like, "Swipe right")
                    move(.nope, "Swipe left · reject")
                    move(.never, "Swipe down · super reject")
                }
                VStack(alignment: .leading, spacing: 10) {
                    rule(.perfect, "Everyone super liked it.")
                    rule(.match, "Everyone liked or super liked it.")
                    rule(.debate, "Someone super liked it and someone rejected it.")
                    rule(.trash, "Anyone super rejected it, or everyone rejected it. Once someone super rejects a card, it skips the stack for everyone else.")
                }
            }
            .padding(.top, 12)
        } label: {
            Label("How swiping works", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .tint(Theme.muted)
    }

    private func move(_ vote: Vote, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: vote.symbol)
                .foregroundStyle(vote.color)
                .frame(width: 38, height: 38)
                .background(vote.soft, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(vote.label).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                Text(detail).font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func rule(_ verdict: Verdict, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: verdict.symbol)
                .font(.caption)
                .foregroundStyle(verdict.color)
                .frame(width: 28, height: 28)
                .background(verdict.soft, in: Circle())
            (Text(verdict.label).bold().foregroundStyle(Theme.ink) + Text("  " + text).foregroundStyle(Theme.muted))
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}

struct DashedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.vertical, 12)
            .background(Color.clear)
            .overlay(Capsule().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}
