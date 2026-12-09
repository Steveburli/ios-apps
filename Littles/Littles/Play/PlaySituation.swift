import SwiftUI
import LittlesKit

/// The three situation pickers at the top of Play (Where are we, Who is
/// here, Play style), plus No setup / DIY and Favorites.
struct SituationCard: View {
    @Binding var spot: PlaySpot?
    @Binding var justMe: Bool
    @Binding var style: PlayStyle?
    @Binding var setup: PlaySetup?
    @Binding var favoritesOnly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row("Where are we") {
                chip("📍 Anywhere", on: spot == nil) { spot = nil }
                ForEach(PlaySpot.allCases) { place in
                    chip("\(place.emoji) \(place.title)", on: spot == place) { spot = spot == place ? nil : place }
                }
            }
            row("Who is here") {
                chip("🙋 Just me", on: justMe) { justMe = true }
                chip("👫 Both of us", on: !justMe) { justMe = false }
            }
            row("Play style") {
                chip("Any", on: style == nil) { style = nil }
                chip("🤝 Together", on: style == .together) { style = style == .together ? nil : .together }
                chip("🧸 On their own", on: style == .solo) { style = style == .solo ? nil : .solo }
            }
            row("Setup") {
                chip("Any", on: setup == nil) { setup = nil }
                chip("⚡️ No setup", on: setup == .ready) { setup = setup == .ready ? nil : .ready }
                chip("✂️ DIY", on: setup == .diy) { setup = setup == .diy ? nil : .diy }
                chip(favoritesOnly ? "♥ Favorites" : "♡ Favorites", on: favoritesOnly) { favoritesOnly.toggle() }
            }
        }
        .card()
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.heavy))
                .textCase(.uppercase)
                .foregroundStyle(Theme.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { content() }
            }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .foregroundStyle(on ? Color.white : Theme.ink)
                .background(on ? Theme.accent : Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(on ? Theme.accent : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// On the detail page: the tweak for each kid who's playing.
struct TweaksCard: View {
    @EnvironmentObject var model: AppModel
    let activity: Activity
    let kidIDs: [String]

    var body: some View {
        let rows: [KidTweak] = kidIDs.compactMap { id in
            guard let kid = model.kid(id), let text = activity.tweak(forAgeMonths: kid.ageMonths(on: Date())) else { return nil }
            return KidTweak(kid: kid, text: text)
        }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("For each boy").font(.headline)
                ForEach(rows) { row in
                    let kid = row.kid
                    let text = row.text
                    HStack(alignment: .top, spacing: 10) {
                        Text(kid.emoji)
                            .frame(width: 30, height: 30)
                            .background(Theme.color(kid).opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(kid.name) · \(kid.ageLabel(on: Date()))")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.color(kid))
                            Text(text).font(.subheadline).foregroundStyle(Theme.ink)
                        }
                    }
                }
            }
            .card()
        }
    }
}

private struct KidTweak: Identifiable {
    let kid: Kid
    let text: String
    var id: String { kid.id }
}

/// "How did it go?": a thumbs up or down and a short note, plus past notes.
struct TriedItCard: View {
    @EnvironmentObject var model: AppModel
    let activity: Activity
    let kidIDs: [String]
    @State private var note = ""
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tried it?").font(.headline)
            if saved {
                Label("Saved for today. Play will show it more (or less) from now on.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.good)
            } else {
                TextField("A short note: what worked, what to change", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                HStack(spacing: 10) {
                    Button { save(hit: true) } label: {
                        Label("They loved it", systemImage: "hand.thumbsup.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { save(hit: false) } label: {
                        Label("Not a hit", systemImage: "hand.thumbsdown").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            let past = model.tries(activity.id)
            if !past.isEmpty {
                Divider()
                ForEach(past.prefix(5)) { entry in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: entry.hit ? "hand.thumbsup.fill" : "hand.thumbsdown")
                            .font(.caption)
                            .foregroundStyle(entry.hit ? Theme.good : Theme.muted)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.day).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                            if !entry.note.isEmpty {
                                Text(entry.note).font(.subheadline).foregroundStyle(Theme.ink)
                            }
                        }
                    }
                }
            }
        }
        .card()
    }

    private func save(hit: Bool) {
        model.markDone(activity.id, kidIDs: kidIDs, hit: hit, note: note)
        saved = true
    }
}
