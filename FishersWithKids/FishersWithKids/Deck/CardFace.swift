import FWKKit
import SwiftUI
import UIKit

/// The front and back of a place card.
struct CardFace: View {
    let card: Candidate
    let kids: [AgeBand]
    let origin: Origin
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
                        fact("car.fill", "\(card.drive) min")
                        fact("dollarsign.circle", place.cost.label)
                        if place.stars > 0 { fact("star.fill", String(format: "%.1f", place.stars)) }
                    }
                    Label(card.openStatus, systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                    ForEach(kids) { band in
                        let line = Ranker.ageLine(band, place: place)
                        Label(line.text, systemImage: line.fits == true ? "checkmark.circle.fill"
                              : line.fits == false ? "minus.circle" : "questionmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(line.fits == true ? Theme.ink : Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Label(card.reason, systemImage: "sparkles")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accent)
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
            if let name = place.photo, let photo = UIImage(named: name) {
                Image(uiImage: photo).resizable().scaledToFill()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            } else {
                place.category.tint
                Image(systemName: place.category.symbol)
                    .font(.system(size: 110, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.22))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 14)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(place.category.title.uppercased())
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
            VStack(alignment: .leading, spacing: 2) {
                Text("Hours").font(.headline)
                HoursList(place: place, on: card.plan.arrive)
            }
            row("Leave by", "\(LocalTime.clock(card.plan.leaveBy)) from \(origin.phrase)")
            row("Parking", place.parking.isEmpty ? "Not listed" : place.parking)
            row("Pairs well with", pairNames.isEmpty ? "Nothing listed yet" : pairNames.joined(separator: ", "))
            Spacer(minLength: 0)
            Text("Tap to flip back").font(.caption).foregroundStyle(Theme.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline)
            Text(value).font(.subheadline).foregroundStyle(Theme.muted).lineLimit(3)
        }
    }
}

/// A week of opening hours.
struct HoursList: View {
    let place: Place
    /// The day to highlight.
    let on: Date

    var body: some View {
        if let hours = place.hours, !hours.days.isEmpty {
            let today = LocalTime.calendar.component(.weekday, from: on) - 1
            VStack(alignment: .leading, spacing: 1) {
                ForEach(0..<7, id: \.self) { index in
                    HStack {
                        Text(WeeklyHours.dayKeys[index].capitalized).frame(width: 40, alignment: .leading)
                        Text(range(hours.days[WeeklyHours.dayKeys[index]]))
                    }
                    .fontWeight(index == today ? .bold : .regular)
                }
                if !hours.months.isEmpty { Text("Seasonal: open part of the year") }
                if !hours.confirmed { Text("Not confirmed. Check before you go.") }
            }
            .font(.footnote.monospacedDigit())
        } else {
            Text("Hours not listed").font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    private func range(_ times: [String]?) -> String {
        guard let times, times.count == 2 else { return "Closed" }
        return "\(clock(times[0])) – \(clock(times[1]))"
    }

    private func clock(_ text: String) -> String {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return text }
        let hour = parts[0] % 12 == 0 ? 12 : parts[0] % 12
        let half = parts[0] % 24 < 12 ? "AM" : "PM"
        return parts[1] == 0 ? "\(hour) \(half)" : String(format: "%d:%02d %@", hour, parts[1], half)
    }
}
