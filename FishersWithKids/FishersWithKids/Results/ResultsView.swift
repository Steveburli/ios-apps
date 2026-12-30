import FWKKit
import SwiftUI

struct ResultsView: View {
    @Environment(AppModel.self) private var model
    @State private var comparing = Screenshots.screen == "compare" || Screenshots.screen == "detail"

    var body: some View {
        let outcomes = model.outcomes
        let ids = outcomes.flatMap(\.ids)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if outcomes.isEmpty {
                    nothing
                } else {
                    ForEach(outcomes, id: \.title) { outcome in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(outcome.title).font(.largeTitle.weight(.heavy))
                            Text(outcome.note).foregroundStyle(Theme.muted)
                        }
                        ForEach(outcome.ids.compactMap(model.card)) { card in
                            row(card)
                        }
                    }
                    if ids.count > 1 {
                        Button {
                            comparing = true
                        } label: {
                            Label("Compare side by side", systemImage: "rectangle.split.2x1")
                        }
                        .buttonStyle(BigButtonStyle())
                    }
                    Button("Swipe again") { model.swipeAgain() }
                        .buttonStyle(BigButtonStyle())
                    Button("Start over") { model.startOver() }
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $comparing) {
            CompareView(cards: ids.compactMap(model.card))
        }
    }

    private func row(_ card: Candidate) -> some View {
        Panel {
            HStack(spacing: 12) {
                Image(systemName: card.category.symbol)
                    .font(.title2)
                    .foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(card.category.tint, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.place.name).font(.headline)
                    Text([card.drive.map { "\($0) min" }, card.place.costLabel, card.open.text].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            Button("Pick this one") { model.choose(card) }
                .buttonStyle(BigButtonStyle(primary: true))
        }
    }

    private var nothing: some View {
        VStack(spacing: 14) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 54))
                .foregroundStyle(Theme.accent)
                .padding(.top, 60)
                .accessibilityHidden(true)
            Text("No match this time").font(.title.weight(.heavy))
            Text(model.solo ? "Nothing got a Like." : "There's nothing you both want in this deck.")
                .foregroundStyle(Theme.muted)
            if let wider = model.widened(fresh: true) {
                Button("Widen it (\(wider.count) new)") { model.widen(fresh: true) }
                    .buttonStyle(BigButtonStyle(primary: true))
            }
            Button("New deck") { model.edit(.what) }
                .buttonStyle(BigButtonStyle())
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
