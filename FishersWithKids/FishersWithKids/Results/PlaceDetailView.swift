import FWKKit
import SwiftUI

/// Everything else about one place.
struct PlaceDetailView: View {
    @Environment(AppModel.self) private var model
    let card: Candidate

    var body: some View {
        let place = card.place
        let food = Outing.nearbyFood(to: place, catalog: model.catalog).filter { !model.never.contains($0.id) }.prefix(3)
        let pairs = place.pairsWellWith.compactMap(model.catalog.place).filter { !model.never.contains($0.id) }
        let trails = Outing.nearbyTrails(to: place, catalog: model.catalog)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(place.name).font(.title.weight(.heavy))
                Panel {
                    Text("Nearby treat or meal").font(.headline)
                    if food.isEmpty { Text("Nothing listed within 10 minutes.").foregroundStyle(Theme.muted) }
                    ForEach(Array(food)) { nearby($0) }
                }
                if !pairs.isEmpty || !trails.isEmpty {
                    Panel {
                        Text("Pairs well with").font(.headline)
                        ForEach(pairs) { nearby($0) }
                        ForEach(trails) { trail in
                            Label("\(trail.name)\(trail.miles.map { " · \($0) mi" } ?? "")", systemImage: "figure.walk")
                        }
                    }
                }
                if !place.videos.isEmpty {
                    Panel {
                        Text("Parent videos").font(.headline)
                        ForEach(place.videos.prefix(3)) { video in
                            if let url = URL(string: video.url), url.scheme == "https" {
                                Link(destination: url) {
                                    HStack(spacing: 12) {
                                        Image(systemName: "play.rectangle.fill").font(.title2)
                                        VStack(alignment: .leading) {
                                            Text(video.title).font(.subheadline.weight(.semibold))
                                            Text("By \(video.creator) · opens in your browser")
                                                .font(.caption)
                                                .foregroundStyle(Theme.muted)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .multilineTextAlignment(.leading)
                                }
                            }
                        }
                    }
                }
                Panel {
                    Text("Practical").font(.headline)
                    line("parkingsign", place.parking.isEmpty ? "Parking not listed" : place.parking)
                    line("toilet", place.restrooms.isEmpty ? "Restrooms not listed" : place.restrooms)
                    line("stroller", place.strollerFriendly ? "Stroller-friendly" : "Hard with a stroller")
                    if !place.costNote.isEmpty { line("dollarsign.circle", place.costNote) }
                    if let note = place.ageHardLimit?.note { line("person.badge.shield.checkmark", note) }
                    if !place.address.isEmpty { line("mappin.and.ellipse", place.address) }
                }
                Panel {
                    Label(place.stars > 0 ? String(format: "%.1f of 5", place.stars) : "Not rated yet",
                          systemImage: "star.fill")
                        .font(.headline)
                    if !place.parentTip.isEmpty { Text("Parent tip: \(place.parentTip)") }
                }
                if model.catalog.isSample { SampleNotice() }
                Button("Pick this one") { model.choose(card) }
                    .buttonStyle(BigButtonStyle(primary: true))
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func nearby(_ place: Place) -> some View {
        HStack {
            Label(place.name, systemImage: place.category.symbol)
            Spacer()
            Text("\(card.place.point.driveMinutes(to: place.point)) min").foregroundStyle(Theme.muted)
        }
        .font(.subheadline)
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline)
    }
}
