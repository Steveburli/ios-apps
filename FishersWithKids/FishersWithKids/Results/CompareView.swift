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
            .navigationDestination(item: $detail) { PlaceDetailView(card: $0) }
            .onAppear {
                if Screenshots.screen == "detail" { detail = cards.first }
            }
        }
    }

    private func column(_ card: Candidate) -> some View {
        let place = card.place
        let nap = Outing.napVerdict(card.plan, kids: model.who)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: place.category.symbol)
                    .font(.title)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(place.category.tint, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                Text(place.name)
                    .font(.headline)
                    .lineLimit(3, reservesSpace: true)
            }
            section("Fits") {
                ForEach(model.who.sorted()) { band in
                    let fit = Ranker.ageLine(band, place: place)
                    Label(fit.fits == nil ? "\(band.title): ?" : band.title,
                          systemImage: fit.fits == true ? "checkmark.circle.fill"
                            : fit.fits == false ? "minus.circle" : "questionmark.circle")
                        .accessibilityLabel(fit.text)
                }
            }
            section("Timing") {
                Text("\(card.drive) min drive")
                Text("Leave by \(LocalTime.clock(card.plan.leaveBy))")
                Text(nap ?? "No naps to plan around")
                    .lineLimit(3, reservesSpace: true)
            }
            section("Cost") { Text(place.cost.label) }
            section("Weather") { Text(Outing.weatherTag(place.setting)) }
            Button("More") { detail = card }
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
