import FWKKit
import SwiftUI

/// The front and back of a place card.
struct CardFace: View {
    let card: Candidate
    let kids: [AgeBand]
    /// "Playground".
    let kind: String
    var nap: Outing.NapMath?
    var pairNames: [String] = []
    var flipped = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Group {
            if flipped { back } else { front }
        }
        .background(Theme.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 12)
        .contentShape(shape)
    }

    private var place: Place { card.place }

    private var front: some View {
        GeometryReader { box in
            VStack(spacing: 0) {
                header
                    .frame(width: box.size.width, height: max(120, box.size.height * 0.34))
                    .clipped()
                VStack(alignment: .leading, spacing: 8) {
                    FlowLayout(spacing: 8) {
                        if let drive = card.drive { fact("car.fill", "\(drive) min") }
                        fact("dollarsign.circle", place.costLabel)
                        if place.starCount > 0 { fact("star.fill", "\(place.starCount) of 5") }
                    }
                    Label(card.open.text, systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                    ForEach(kids) { band in
                        let line = Engine.ageLine(band, place: place)
                        Label(line.text, systemImage: line.fits == true ? "checkmark.circle.fill"
                              : line.fits == false ? "minus.circle" : "questionmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(line.fits == true ? Theme.ink : Theme.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Label(card.reason, systemImage: "sparkles")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(4)
                    Text("Tap for hours and parking")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
        }
    }

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            card.category.tint
            Image(systemName: card.category.symbol)
                .font(.system(size: 110, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.22))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(kind.uppercased())
                    .font(.caption.weight(.heavy))
                    .tracking(1.2)
                Text(place.name)
                    .font(.system(size: 28, weight: .heavy))
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(Color.white)
            .padding(18)
        }
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.sunk, in: Capsule())
    }

    private var back: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(place.name).font(.title2.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.7)
            row("Hours", place.hours ?? "Not listed", lines: 6)
            if let nap { row("Nap Math", nap.text) }
            row("Parking", place.practical("parking") ?? "Not listed", lines: 5)
            row("Pairs well with", pairNames.isEmpty ? "Nothing listed yet" : pairNames.joined(separator: ", "))
            Spacer(minLength: 0)
            Text("Tap to flip back").font(.caption).foregroundStyle(Theme.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ title: String, _ value: String, lines: Int = 3) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline)
            Text(value).font(.subheadline).foregroundStyle(Theme.muted).lineLimit(lines)
        }
    }
}
