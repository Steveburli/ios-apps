import FWKKit
import SwiftUI

/// Everything else about one place.
struct PlaceDetailView: View {
    @Environment(AppModel.self) private var model
    let card: Candidate
    let onPick: () -> Void

    var body: some View {
        let place = card.place
        let food = Array(model.secondOptions(after: card).prefix(1))
        let pairs = Array(model.pairings(for: place).prefix(3))
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(place.name).font(.title.weight(.heavy))
                if !food.isEmpty || !pairs.isEmpty {
                    Panel {
                        Text("Nearby").font(.headline)
                        ForEach(food, id: \.place.id) { stop in
                            HStack {
                                Label(stop.place.name, systemImage: stop.category.symbol)
                                Spacer()
                                Text("\(stop.drive) min").foregroundStyle(Theme.muted)
                            }
                            .font(.subheadline)
                        }
                        if !pairs.isEmpty {
                            Text("Pairs well with").font(.subheadline.weight(.semibold))
                            ForEach(pairs, id: \.name) { pair in
                                line("figure.walk", "\(pair.name) (\(pair.title))")
                            }
                        }
                    }
                }
                VideoLinks(videos: place.clips)
                Panel {
                    Text("Practical").font(.headline)
                    line("parkingsign", place.practical("parking") ?? "Parking not listed")
                    line("toilet", place.practical("restrooms") ?? "Restrooms and changing tables not listed")
                    line("clock", "\(card.open.text). \(place.hours ?? "Hours not listed")")
                    line("dollarsign.circle", place.costText ?? "Cost not listed")
                    if place.has("stroller") { line("stroller", "Stroller-friendly") }
                    if !place.fullAddress.isEmpty { line("mappin.and.ellipse", place.fullAddress) }
                    if let url = place.website.flatMap(URL.init(string:)), url.scheme == "https" {
                        Link(destination: url) { Label("Their website", systemImage: "safari") }
                            .font(.subheadline.weight(.semibold))
                    }
                }
                Panel {
                    Label(place.starCount > 0 ? "\(place.starCount) of 5 stars" : "Not rated yet", systemImage: "star.fill")
                        .font(.headline)
                    if let tip = place.parentTip { Text("Parent tip: \(tip)").font(.subheadline) }
                }
                Button("Pick this one") { onPick() }
                    .buttonStyle(BigButtonStyle(primary: true))
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline)
    }
}

/// Parent videos, as links that open outside the app. Never embedded.
struct VideoLinks: View {
    let videos: [VideoLink]

    var body: some View {
        if !videos.isEmpty {
            Panel {
                Text("Parent videos").font(.headline)
                ForEach(videos) { video in
                    if let url = video.link {
                        Link(destination: url) {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "play.rectangle.fill").font(.title2)
                                VStack(alignment: .leading) {
                                    Text(video.takeaway ?? "A video of this place")
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(3)
                                    Text("\(video.by.map { "By \($0) · " } ?? "")opens \(video.platform)")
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
    }
}
