import FWKKit
import SwiftUI

/// The card stack, copied from Mutual: drag right to Like, left for Nope, up to
/// Love, down for Never. The buttons do the same. Tapping a card flips it.
struct SwipeStack: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The second round has no Never.
    let allowsNever: Bool

    @State private var drag: CGSize = .zero
    @State private var flying: (cardID: String, vote: Vote)?
    @State private var voteCount = 0
    @State private var stackSize = CGSize(width: 360, height: 520)
    @State private var flippedID: String?

    init(allowsNever: Bool, showBack: String? = nil) {
        self.allowsNever = allowsNever
        _flippedID = State(initialValue: showBack)
    }

    private var votes: [Vote] { allowsNever ? [.never, .nope, .like, .love] : [.nope, .like, .love] }

    var body: some View {
        let queue = model.queue
        let total = model.swipeTotal
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text("\(total - queue.count) / \(total)")
                ProgressView(value: Double(total - queue.count), total: Double(max(1, total)))
                Text("\(queue.count) left")
            }
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Theme.muted)
            .accessibilityElement(children: .combine)

            GeometryReader { proxy in
                ZStack {
                    ForEach(Array(queue.prefix(3).enumerated()).reversed(), id: \.element.id) { index, card in
                        cardLayer(card, index: index, size: proxy.size)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .onAppear { stackSize = proxy.size }
                .onChange(of: proxy.size) { _, size in stackSize = size }
            }

            HStack(alignment: .bottom, spacing: 22) {
                ForEach(votes) { control($0) }
            }

            HStack {
                Text(allowsNever ? "← nope · → like · ↑ love · ↓ never" : "← nope · → like · ↑ love")
                    .accessibilityHidden(true)
                Spacer()
                Button {
                    flippedID = nil
                    model.undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(!model.canUndo)
                .font(.footnote.weight(.semibold))
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .sensoryFeedback(.impact(weight: .light), trigger: voteCount)
    }

    @ViewBuilder
    private func cardLayer(_ card: Candidate, index: Int, size: CGSize) -> some View {
        // While the top card flies off, the next one moves up into its place.
        let position = flying != nil && index > 0 ? index - 1 : index
        let isTop = index == 0
        CardFace(card: card, kids: model.played.kids, kind: model.title(card.category),
                 nap: Outing.napMath(drive: card.drive, category: card.category, when: model.played.when, now: model.now),
                 pairNames: model.pairings(for: card.place).prefix(3).map(\.name),
                 flipped: isTop && flippedID == card.id)
            .overlay { if isTop { stampView } }
            .frame(width: size.width, height: max(0, size.height - 24))
            .scaleEffect(position == 0 ? 1 : position == 1 ? 0.95 : 0.9)
            .offset(y: position == 0 ? 0 : position == 1 ? 12 : 24)
            .offset(isTop ? drag : .zero)
            .rotationEffect(.degrees(isTop ? drag.width * 0.05 : 0))
            .allowsHitTesting(isTop && flying == nil)
            .gesture(dragGesture(card, size: size))
            .onTapGesture {
                if isTop { flippedID = flippedID == card.id ? nil : card.id }
            }
            .accessibilityElement(children: .combine)
            .accessibilityHidden(!isTop)
            .accessibilityHint("Double-tap to flip the card. Swipe up or down for actions.")
            .accessibilityActions {
                ForEach(votes) { vote in
                    Button(vote.label) { fling(card, vote, size: size) }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: position)
            .zIndex(Double(3 - index))
    }

    private func direction(_ offset: CGSize) -> Vote {
        if abs(offset.height) > abs(offset.width) && (offset.height < 0 || allowsNever) {
            return offset.height < 0 ? .love : .never
        }
        return offset.width > 0 ? .like : .nope
    }

    @ViewBuilder
    private var stampView: some View {
        let stamped: (Vote, Double)? = {
            if let flying { return (flying.vote, 1) }
            guard drag != .zero else { return nil }
            let vote = direction(drag)
            let distance = vote == .like || vote == .nope ? abs(drag.width) : abs(drag.height)
            return (vote, min(1, max(0, (distance - 15) / 90)))
        }()
        if let stamped {
            let vote = stamped.0
            Text(vote.label.uppercased())
                .font(.system(size: 30, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(vote.color)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(vote.color, lineWidth: 4))
                .rotationEffect(.degrees(vote == .like ? -14 : vote == .nope ? 14 : -7))
                .opacity(stamped.1)
                .allowsHitTesting(false)
        }
    }

    private func dragGesture(_ card: Candidate, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard flying == nil else { return }
                drag = value.translation
            }
            .onEnded { value in
                guard flying == nil else { return }
                let vote = direction(value.translation)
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

    private func control(_ vote: Vote) -> some View {
        let big = vote == .nope || vote == .like
        return Button {
            if let card = model.queue.first { fling(card, vote, size: stackSize) }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: vote.symbol)
                    .font(.system(size: big ? 28 : 23, weight: .bold))
                    .foregroundStyle(vote.color)
                    .frame(width: big ? 66 : 56, height: big ? 66 : 56)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1.5))
                Text(vote.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .disabled(flying != nil)
        .accessibilityLabel(vote.label)
    }

    private func fling(_ card: Candidate, _ vote: Vote, size: CGSize) {
        guard flying == nil else { return }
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
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                drag = .zero
                flying = nil
                flippedID = nil
            }
            model.vote(vote, on: card.id)
            voteCount += 1
        }
    }
}
