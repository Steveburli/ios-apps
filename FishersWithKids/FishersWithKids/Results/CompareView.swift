import FWKKit
import SwiftUI

/// The matches side by side, two on screen at a time.
struct CompareView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let cards: [Candidate]
    @State private var detail: Candidate?

    var body: some View {
        NavigationStack {
            ScrollView {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(cards) { card in
                            column(card)
                                .containerRelativeFrame(.horizontal, count: 2, spacing: 12)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .padding(.vertical, 12)
            }
            .background(Theme.bg)
            .navigationTitle("Compare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(item: $detail) { card in
                PlaceDetailView(card: card) {
                    dismiss()
                    model.choose(card)
                }
            }
            .onAppear {
                if Screenshots.screen == "detail" { detail = cards.first }
            }
        }
    }

    private func column(_ card: Candidate) -> some View {
        let place = card.place
        let plan = model.plan(card)
        let nap = Outing.napMath(drive: card.drive, category: card.category, when: model.played.when, now: model.now)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: card.category.symbol)
                    .font(.title)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(card.category.tint, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                Text(place.name)
                    .font(.headline)
                    .lineLimit(3, reservesSpace: true)
            }
            if !model.played.kids.isEmpty {
                section("Fits") {
                    ForEach(model.played.kids) { band in
                        let fit = Engine.ageLine(band, place: place)
                        Label(fit.fits == nil ? "\(band.title): ?" : band.title,
                              systemImage: fit.fits == true ? "checkmark.circle.fill"
                                : fit.fits == false ? "minus.circle" : "questionmark.circle")
                            .accessibilityLabel(fit.text)
                    }
                }
            }
            section("Timing") {
                Text(card.drive.map { "\($0) min drive" } ?? "Drive time not listed")
                Text("Leave about \(LocalTime.clock(plan.leaveBy))")
                Text(Outing.napVerdict(plan, kids: model.played.who) ?? "No naps to plan around")
                    .lineLimit(3, reservesSpace: true)
                if let nap { Text(nap.text).lineLimit(3, reservesSpace: true) }
            }
            section("Cost") {
                Text(Outing.groupCost(place, kids: model.played.who.count) ?? place.costLabel)
                    .lineLimit(3, reservesSpace: true)
            }
            section("Weather") {
                Text(Outing.weatherTag(place, category: card.category))
                if Outing.isIndoors(place, category: card.category) == false,
                   let line = model.forecast?.line(for: Day(plan.arrive)) {
                    Text(line)
                }
            }
            Button("More about this place") { detail = card }
                .buttonStyle(BigButtonStyle())
            Button("Pick this one") {
                dismiss()
                model.choose(card)
            }
            .buttonStyle(BigButtonStyle(primary: true))
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.line))
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Theme.muted)
            content()
                .font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
