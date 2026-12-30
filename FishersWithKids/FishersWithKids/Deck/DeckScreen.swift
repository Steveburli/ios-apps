import FWKKit
import SwiftUI

/// Both rounds of swiping.
struct DeckScreen: View {
    @Environment(AppModel.self) private var model
    @State private var showHidden = false

    var body: some View {
        let second = model.stage == .second
        VStack(spacing: 10) {
            HStack {
                if second {
                    Text("Round 2").font(.headline)
                } else {
                    Button { model.edit(.who) } label: { Label("Change", systemImage: "chevron.left") }
                }
                Spacer()
                if !second && !model.never.isEmpty {
                    Button { showHidden = true } label: { Label("Hidden places", systemImage: "eye.slash") }
                }
            }
            .font(.footnote.weight(.semibold))
            .frame(minHeight: 36)
            .padding(.horizontal, 20)

            if second {
                Text("Your turn. Love, Like or Nope each one.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            } else {
                // The review screen comes back when a blank is changed.
                SentenceView(size: .subheadline)
                    .padding(.horizontal, 20)
                if model.cards.count < Engine.fewCards, !model.cards.isEmpty, let wider = model.widened(fresh: false) {
                    widenBanner(wider)
                }
            }

            if model.cards.isEmpty {
                empty
            } else {
                SwipeStack(allowsNever: !second, showBack: Screenshots.screen == "deckback" ? model.queue.first?.id : nil)
                    .id(second)
            }
        }
        .sheet(isPresented: $showHidden) { HiddenPlacesView() }
    }

    private func widenBanner(_ wider: Engine.Widened) -> some View {
        HStack {
            Text("Only \(model.cards.count) fit.").font(.footnote)
            Spacer()
            Button("Widen it (\(wider.count))") { model.widen(fresh: false) }
                .font(.footnote.weight(.bold))
        }
        .padding(12)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("Nothing fits").font(.title.weight(.heavy))
            Text("Everything is closed, too far or filtered out.")
                .foregroundStyle(Theme.muted)
            if let wider = model.widened(fresh: false) {
                Button("Widen it (\(wider.count))") { model.widen(fresh: false) }
                    .buttonStyle(BigButtonStyle(primary: true))
                Text("Adds: \(wider.changes.joined(separator: ", "))")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Button("Change my sentence") { model.edit(.when) }
                .buttonStyle(BigButtonStyle())
            Spacer()
        }
        .multilineTextAlignment(.center)
        .padding(24)
    }
}

/// Between the rounds. Nothing about round 1 shows here.
struct HandoffView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                .font(.system(size: 72))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("Hand the phone to your spouse")
                .font(.largeTitle.weight(.heavy))
                .multilineTextAlignment(.center)
            Text("Your picks stay hidden until you're both done.")
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer()
            Button("Start") { model.startSecondRound() }
                .buttonStyle(BigButtonStyle(primary: true))
            Button("Just me today") { model.justMe() }
                .font(.footnote.weight(.semibold))
                .padding(.vertical, 8)
        }
        .padding(24)
    }
}
