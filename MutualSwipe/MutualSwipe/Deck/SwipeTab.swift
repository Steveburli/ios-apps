import SwiftUI
import MutualKit

/// The card stack: drag right to like, left to reject, up to super like,
/// down to super reject. The four buttons do the same.
struct SwipeTab: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let deck: Deck
    let state: DeckState
    let showTab: (Session.DeckTab) -> Void
    /// The simple player view: always the round, and the down swipe only
    /// counts as this person's own "Not for me".
    var player = false

    @State private var drag: CGSize = .zero
    @State private var flying: (cardID: String, vote: Vote)?
    @State private var voteCount = 0
    @State private var stackSize = CGSize(width: 400, height: 600)

    @State private var retiring: Card?
    /// Also skip cards someone else rejected, not just their super rejects.
    @AppStorage("skipOthersRejects") private var skipRejects = false

    /// The deck as this person swipes it, with the skip choice applied.
    private var shown: DeckState { skipRejects ? state.skippingRejects() : state }

    private var me: String? { session.me(in: deck.groupID, store: store) }
    /// The round on screen, or nil for vetting.
    private var round: String? { player || session.showsRound(deck) ? deck.activeRound : nil }
    /// Undo is kept per deck and person, and per round.
    private var undoDeck: String { round.map { deck.id + "#" + $0 } ?? deck.id }

    var body: some View {
        let total = shown.cards.count
        let done = total - shown.queue.count
        VStack(spacing: 12) {
            if me != nil && total > 0 {
                HStack(spacing: 10) {
                    (Text("\(done)").bold().foregroundStyle(Theme.ink) + Text(" / \(total)"))
                    ProgressView(value: Double(done), total: Double(max(1, total)))
                        .tint(Theme.accent)
                    Text("\(shown.queue.count) left")
                    if skipRejects || !state.rejectedByOthers.isEmpty {
                        skipMenu
                    }
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.muted)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(done) of \(total) swiped, \(shown.queue.count) left")
            }

            GeometryReader { proxy in
                stack(size: proxy.size)
                    .onAppear { stackSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in stackSize = size }
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(maxWidth: 410, minHeight: 320, maxHeight: 640)
            .frame(maxWidth: .infinity)

            if showingCards {
                controls
            }

            HStack {
                Text(player ? "← nope · → like · ↑ love · ↓ not for me" : round == nil ? "← nope · → like · ↑ love · ↓ never" : "↓ not tonight")
                    .accessibilityHidden(true)
                Spacer()
                if !player, round != nil, showingCards, store.canWrite(deck.groupID), let top = shown.queue.first {
                    Button {
                        retiring = top
                    } label: {
                        Label("Never, for good", systemImage: "nosign")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Vote.never.color)
                    .padding(.trailing, 8)
                }
                Button {
                    undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(!canUndo)
                .font(.footnote.weight(.semibold))
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .sensoryFeedback(.impact(weight: .light), trigger: voteCount)
        .confirmationDialog(retiring.map { "Never “\($0.title)”, for good?" } ?? "",
                            isPresented: Binding(get: { retiring != nil }, set: { if !$0 { retiring = nil } }),
                            titleVisibility: .visible, presenting: retiring) { card in
            Button("Never, for good", role: .destructive) {
                store.retire(card: card.id, by: me.flatMap { store.players[$0]?.name })
                session.show("“\(card.title)” is out for good. Bring it back from the Cards tab.")
            }
        } message: { _ in
            Text("It leaves this deck’s rounds and stacks for everyone. “Not tonight” only hides it until the next round.")
        }
    }

    /// "Cards others turned down": skip only their super rejects (always), or every reject.
    private var skipMenu: some View {
        let count = state.rejectedByOthers.count
        return Menu {
            Section {
                Picker("Cards others turned down", selection: $skipRejects) {
                    Text("Only skip super rejects").tag(false)
                    Text(count > 0 ? "Skip every reject (\(count))" : "Skip every reject").tag(true)
                }
            } footer: {
                Text("Cards someone super rejected are always out of your stack. Skipped cards stay in the deck and in Results.")
            }
        } label: {
            Image(systemName: skipRejects ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.body)
                .foregroundStyle(skipRejects ? Theme.accent : Theme.muted)
        }
        .accessibilityLabel(skipRejects ? "Skipping cards others rejected" : "Skip cards others rejected")
        .onChange(of: skipRejects) { _, on in
            if on, count > 0 {
                session.show("Skipping \(count) card\(count == 1 ? "" : "s") someone else rejected")
            }
        }
    }

    private var showingCards: Bool {
        me != nil && !shown.queue.isEmpty
    }

    private var canUndo: Bool {
        guard let me else { return false }
        return store.canWrite(deck.groupID) && session.canUndo(deck: undoDeck, player: me)
    }

    // MARK: Stack

    @ViewBuilder
    private func stack(size: CGSize) -> some View {
        if me == nil {
            StackMessage {
                Text("Who’s swiping?").font(Theme.display(25, weight: .bold))
                Text("Pick your name so your votes count as yours.").foregroundStyle(Theme.muted)
                Button("Choose your name") { session.sheet = .player(deck.groupID) }
                    .buttonStyle(.mutual(.quiet))
            }
        } else if shown.cards.isEmpty && player {
            StackMessage {
                Text("No cards yet").font(Theme.display(25, weight: .bold))
                Text("Nothing to swipe in this deck yet. Check back soon.").foregroundStyle(Theme.muted)
            }
        } else if shown.queue.isEmpty && player {
            playerDone
        } else if shown.cards.isEmpty && round != nil {
            StackMessage {
                Text("Nothing left in this round").font(Theme.display(25, weight: .bold))
                Text("Every card in it is out for good. Start a new round from the bar above.").foregroundStyle(Theme.muted)
            }
        } else if shown.cards.isEmpty {
            StackMessage {
                Text("No cards yet").font(Theme.display(25, weight: .bold))
                Text("Paste a list, ask an AI app or snap a photo of a menu.").foregroundStyle(Theme.muted)
                Button("Add many cards at once") { session.sheet = .importCards(deck.id) }
                    .buttonStyle(.mutual())
                Button("Add one at a time") { showTab(.cards) }
                    .buttonStyle(.mutual(.quiet))
            }
        } else if shown.queue.isEmpty {
            StackMessage {
                BrandMark().scaleEffect(1.8).padding(.bottom, 8)
                Text(round == nil ? "You’ve swiped all \(shown.cards.count)" : "You’re done with this round")
                    .font(Theme.display(25, weight: .bold))
                Text(doneLine).foregroundStyle(Theme.muted)
                Button("See results") { showTab(.results) }
                    .buttonStyle(.mutual(.quiet))
            }
        } else {
            let top = Array(shown.queue.prefix(3))
            ZStack {
                ForEach(Array(top.enumerated()).reversed(), id: \.element.id) { index, card in
                    cardLayer(card, index: index, size: size)
                }
            }
        }
    }

    /// A player's last card: thanks, and what the group agrees on so far.
    private var playerDone: some View {
        let agreed = shown.cards(.perfect) + shown.cards(.match)
        return StackMessage {
            BrandMark().scaleEffect(1.8).padding(.bottom, 8)
            Text("All done. Thank you!")
                .font(Theme.display(25, weight: .bold))
            if agreed.isEmpty {
                Text("Nothing everyone agrees on yet. \(doneLine)").foregroundStyle(Theme.muted)
            } else {
                Text("So far everyone likes:").foregroundStyle(Theme.muted)
                ForEach(agreed.prefix(3)) { card in
                    Text(card.title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                }
                if agreed.count > 3 {
                    Text("and \(agreed.count - 3) more").font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            Button("Back to your decks") {
                if !session.path.isEmpty { session.path.removeLast() }
            }
            .buttonStyle(.mutual())
            .padding(.top, 6)
        }
    }

    private func label(_ vote: Vote) -> String {
        player && vote == .never ? "Not for me" : vote.label(round: round != nil)
    }

    private var doneLine: String {
        let others = shown.participants.filter { $0 != me }
        if others.isEmpty { return "Nobody else has swiped this deck yet. Invite them from the home screen, or pass the phone." }
        let waiting = others.compactMap { id -> String? in
            let left = shown.remaining(for: id)
            return left > 0 ? "\(store.players[id]?.name ?? "Someone") (\(left) left)" : nil
        }
        return waiting.isEmpty ? "Everyone is done, so the results are final." : "Still swiping: \(waiting.joined(separator: ", "))."
    }

    @ViewBuilder
    private func cardLayer(_ card: Card, index: Int, size: CGSize) -> some View {
        // While the top card flies off, the next one moves up into its place.
        let position = flying != nil && index > 0 ? index - 1 : index
        let isTop = index == 0
        CardFace(card: card, kind: deck.kind, photos: store.images(for: card), stamp: isTop ? stamp : nil, round: round != nil, player: player)
            .frame(width: size.width, height: max(0, size.height - 20))
            .scaleEffect(position == 0 ? 1 : position == 1 ? 0.95 : 0.9)
            .offset(y: position == 0 ? 0 : position == 1 ? 12 : 24)
            .offset(isTop ? drag : .zero)
            .rotationEffect(.degrees(isTop ? drag.width * 0.05 : 0))
            .allowsHitTesting(isTop && flying == nil)
            .gesture(dragGesture(card, size: size))
            .onTapGesture { if isTop { session.sheet = .card(card.id) } }
            .accessibilityHidden(!isTop)
            .accessibilityHint("Double-tap for details and photos. Swipe up or down for actions.")
            .accessibilityActions {
                ForEach(Vote.allCases) { vote in
                    Button(player && vote == .never ? "Not for me" : vote.long(round: round != nil)) { fling(card, vote, size: size) }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: position)
            .zIndex(Double(3 - index))
    }

    /// Which stamp shows on the top card, and how strongly.
    private var stamp: (vote: Vote, opacity: Double)? {
        if let flying { return (flying.vote, 1) }
        guard drag != .zero else { return nil }
        let vote = Self.direction(drag)
        let distance = vote == .like || vote == .nope ? abs(drag.width) : abs(drag.height)
        return (vote, min(1, max(0, (distance - 15) / 90)))
    }

    static func direction(_ offset: CGSize) -> Vote {
        if abs(offset.height) > abs(offset.width) { return offset.height < 0 ? .love : .never }
        return offset.width > 0 ? .like : .nope
    }

    private func dragGesture(_ card: Card, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard flying == nil else { return }
                drag = value.translation
            }
            .onEnded { value in
                guard flying == nil else { return }
                let vote = Self.direction(value.translation)
                let horizontal = vote == .like || vote == .nope
                let distance = horizontal ? abs(value.translation.width) : abs(value.translation.height)
                let projected = horizontal ? abs(value.predictedEndTranslation.width) : abs(value.predictedEndTranslation.height)
                let need = horizontal ? min(110, size.width * 0.28) : min(120, size.height * 0.2)
                if distance > need || (distance > 40 && projected > need * 2) {
                    fling(card, vote, size: size)
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { drag = .zero }
                }
            }
    }

    // MARK: Voting

    private var controls: some View {
        HStack(alignment: .bottom, spacing: 20) {
            control(.never, big: false)
            control(.nope, big: true)
            control(.like, big: true)
            control(.love, big: false)
        }
        .frame(maxWidth: .infinity)
    }

    private func control(_ vote: Vote, big: Bool) -> some View {
        Button {
            if let card = shown.queue.first { fling(card, vote, size: stackSize) }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: vote.symbol)
                    .font(.system(size: big ? 28 : 23, weight: .bold))
                    .foregroundStyle(vote.color)
                    .frame(width: big ? 66 : 54, height: big ? 66 : 54)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                Text(label(vote))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .disabled(flying != nil)
        .accessibilityLabel(vote == .love ? "Love: super like" : vote == .never ? (player ? "Not for me" : round == nil ? "Never: super reject" : "Not tonight") : vote == .nope ? "Nope: reject" : "Like")
    }

    private func fling(_ card: Card, _ vote: Vote, size: CGSize) {
        guard flying == nil, let me else { return }
        guard store.canWrite(deck.groupID) else {
            session.show(Session.readOnlyMessage)
            withAnimation { drag = .zero }
            return
        }
        flying = (card.id, vote)
        let far = max(size.width, size.height) * 1.4
        let target: CGSize
        switch vote {
        case .like: target = CGSize(width: far, height: drag.height)
        case .nope: target = CGSize(width: -far, height: drag.height)
        case .love: target = CGSize(width: drag.width, height: -far)
        case .never: target = CGSize(width: drag.width, height: far)
        }
        let duration = reduceMotion ? 0.06 : 0.3
        withAnimation(.easeIn(duration: duration)) { drag = target }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            // A player's down swipe is only their own no: it never takes the
            // card out of anyone else's stack.
            store.setVote(player && vote == .never ? .nope : vote, card: card.id, player: me, round: round)
            session.pushUndo(card: card.id, deck: undoDeck, player: me)
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                drag = .zero
                flying = nil
            }
            voteCount += 1
        }
    }

    private func undo() {
        guard let me, let cardID = session.popUndo(deck: undoDeck, player: me) else { return }
        store.setVote(nil, card: cardID, player: me, round: round)
    }
}

/// A message where the stack would be.
private struct StackMessage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 10) {
            content
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.ink)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
        .padding(.bottom, 20)
    }
}

/// The colored card: a big faded initial, the title, quick facts, details and tags.
/// With photos, the photo fills the card; with several, tapping the left or
/// right side of the photo flips between them, and bars at the top show which.
struct CardFace: View {
    let card: Card
    let kind: DeckKind
    /// The photos people added, or the ready-made deck's one photo.
    var photos: [UIImage] = []
    var stamp: (vote: Vote, opacity: Double)?
    /// In a round, the down swipe reads "Not tonight".
    var round = false
    /// In the player view, it reads "Not for me".
    var player = false
    @State private var photoIndex = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Group {
            if let plan = card.plan {
                PlanCardContent(card: card, plan: plan, kind: kind)
            } else {
                classic
            }
        }
        .clipShape(shape)
        .overlay { stampView }
        .shadow(color: .black.opacity(0.2), radius: 20, y: 18)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [card.title, card.subtitle]
        if let plan = card.plan { parts.append(plan.summary.replacingOccurrences(of: "\n", with: ". ")) } else { parts.append(card.details) }
        if card.plan == nil && photos.count > 1 { parts.append("\(photos.count) photos") }
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var classic: some View {
        let shown = photos.isEmpty ? nil : photos[min(photoIndex, photos.count - 1)]
        return ZStack(alignment: .topLeading) {
            Theme.cardColor(card.id)
            if let photo = shown {
                GeometryReader { box in
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: box.size.width, height: box.size.height)
                        .clipped()
                        .overlay(alignment: .top) {
                            if photos.count > 1 { flipZones.frame(height: box.size.height * 0.55) }
                        }
                }
                .accessibilityHidden(true)
                LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.22),
                                       .init(color: .black.opacity(0.25), location: 0.4), .init(color: .black.opacity(0.85), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                RadialGradient(colors: [Color.white.opacity(0.17), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
                Text(CardText.initial(card.title))
                    .font(.system(size: 260, weight: .black))
                    .foregroundStyle(Color.white.opacity(0.14))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(x: 8, y: -40)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 9) {
                if photos.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(photos.indices, id: \.self) { index in
                            Capsule()
                                .fill(Color.white.opacity(index == min(photoIndex, photos.count - 1) ? 0.95 : 0.4))
                                .frame(height: 3)
                        }
                    }
                    .allowsHitTesting(false)
                }
                HStack {
                    Text(kind.label.uppercased())
                    Spacer()
                    if !card.link.isEmpty { Text("LINK INSIDE") }
                }
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .opacity(0.88)
                Spacer(minLength: 0)
                Text(card.title)
                    .font(.system(size: 36, weight: .heavy))
                    .minimumScaleFactor(0.6)
                    .lineLimit(4)
                if !card.subtitle.isEmpty {
                    Text(card.subtitle).font(.subheadline.weight(.semibold)).opacity(0.95)
                }
                if let time = card.startsAt {
                    Label(time.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()),
                          systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.95)
                }
                if !card.details.isEmpty {
                    Text(card.details).font(.subheadline).lineLimit(4).opacity(0.94)
                }
                if !card.tags.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(card.tags.prefix(4), id: \.self) { tag in
                            Text(tag)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.2), in: Capsule())
                        }
                    }
                }
                Text("Tap for details").font(.caption.weight(.semibold)).opacity(0.72)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 22)
        }
    }

    /// Two invisible halves over the top of the photo: left goes back, right goes on.
    private var flipZones: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { photoIndex = max(0, min(photoIndex, photos.count - 1) - 1) }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { photoIndex = (min(photoIndex, photos.count - 1) + 1) % photos.count }
        }
    }

    @ViewBuilder
    private var stampView: some View {
        if let stamp {
            let vote = stamp.vote
            Text(player && vote == .never ? "NOT FOR ME" : vote.stamp(round: round))
                .font(.system(size: 30, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(vote.stampColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(vote.stampColor, lineWidth: 4))
                .rotationEffect(.degrees(vote == .like ? -14 : vote == .nope ? 14 : vote == .love ? -7 : 7))
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: vote == .like ? .topLeading : vote == .nope ? .topTrailing : .center)
                .padding(30)
                .opacity(stamp.opacity)
                .allowsHitTesting(false)
        }
    }
}
