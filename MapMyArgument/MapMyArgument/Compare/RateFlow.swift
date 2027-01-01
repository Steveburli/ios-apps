import SwiftUI
import ArgumentKit

/// Rating a friend's map: which sources you trust, how sure you are of each of their
/// claims, and any reasons of your own. Then the comparison, with a link to send back.
struct RateFlow: View {
    @Environment(Store.self) private var store

    /// Kept with the rating, so it opens where you left off.
    var step: Int { store.rating?.step ?? 0 }

    func go(_ newStep: Int) {
        withAnimation { store.rating?.step = newStep }
    }

    var rating: Binding<ArgumentMap> {
        Binding(
            get: { store.rating?.mine ?? ArgumentMap() },
            set: { store.rating?.mine = $0 })
    }

    var body: some View {
        if let theirs = store.rating?.theirs {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Eyebrow("Rating \(theirs.author.isEmpty ? "a friend" : theirs.author)'s argument")
                        Text("“\(theirs.thesis.isEmpty ? theirs.topic : theirs.thesis)”")
                            .font(Theme.display(22))
                            .fixedSize(horizontal: false, vertical: true)
                        switch step {
                        case 0: trust(theirs)
                        case 1: claims(theirs)
                        default: own(theirs)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 12) {
                    if step > 0 {
                        Button("Back") { go(step - 1) }
                            .buttonStyle(SecondaryButtonStyle())
                            .frame(maxWidth: 120)
                    }
                    if step < 2 {
                        Button(step == 0 ? "Rate their claims" : "Next") { go(step + 1) }
                            .buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button("See where we agree") {
                            store.finishRating()
                            store.path = [.compare]
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(16)
                .background(Theme.surface)
            }
            .background(Theme.bg)
            .navigationTitle("Rate")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Nothing to rate", systemImage: "building.columns",
                                   description: Text("Paste a friend's link on the home screen."))
        }
    }

    func trust(_ theirs: ArgumentMap) -> some View {
        let evaluation = Engine.evaluate(theirs)
        return VStack(alignment: .leading, spacing: 14) {
            Text("\(theirs.author.isEmpty ? "Your friend" : theirs.author) built this argument like a building and wants to know what you think. Each pillar is a reason, and what's under it is the evidence. Right now it's \(evaluation.score.percent) stable.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            TowerView(map: theirs, evaluation: evaluation)
            Text("Which sources do you trust? They'll see where your trust differs.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            TrustPickers(map: rating)
            Text("Where do you stand on the topic?").font(.subheadline.weight(.semibold))
            Picker("Stance", selection: rating.stance) {
                ForEach(Stance.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Button("I don't want to rate this", role: .destructive) {
                store.path = []
                store.dropRating()
            }
            .font(.footnote.weight(.semibold))
        }
    }

    func claims(_ theirs: ArgumentMap) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("For each claim: how sure are you it's true, and how much do you know about it? If something's wrong with it, say what.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ForEach(theirs.outline) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(item.label)  \(item.claim.text)").font(.body.weight(.semibold))
                    if !item.claim.sources.isEmpty {
                        Text("Their sources: " + item.claim.sources.map { $0.title.isEmpty ? $0.kind.label : $0.title }.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    ConfidenceSlider(value: rating.claim(item.claim.id).confidence)
                    FamiliarityPicker(value: rating.claim(item.claim.id).familiarity)
                    ObjectionBox(claim: rating.claim(item.claim.id), label: item.label)
                }
                .padding(.vertical, 6)
                Divider()
            }
        }
    }

    func own(_ theirs: ArgumentMap) -> some View {
        @Bindable var store = store
        let theirIDs = Set(theirs.claims.map(\.id))
        let mine = rating.wrappedValue.claims.filter { !theirIDs.contains($0.id) }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Anything they left out? Add your own reasons (optional).")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ForEach(mine) { claim in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Because…", text: rating.claim(claim.id).text, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    ConfidenceSlider(value: rating.claim(claim.id).confidence)
                    Button("Remove", role: .destructive) { rating.wrappedValue.removeClaim(claim.id) }
                        .font(.footnote)
                }
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius))
            }
            Button {
                rating.wrappedValue.claims.append(Claim(confidence: 70))
            } label: {
                Label("Add a reason of my own", systemImage: "plus")
            }
            .buttonStyle(SecondaryButtonStyle())
            VStack(alignment: .leading, spacing: 6) {
                Text("Your name, so they know who it's from").font(.subheadline.weight(.semibold))
                TextField("First name is fine", text: $store.name)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }
}

/// A friend's objection to one claim: their words, with common fallacies to start from.
/// It's kept as the one counter on that claim in their rating. Closed until they want it.
struct ObjectionBox: View {
    @Binding var claim: Claim
    let label: String
    @State private var open = false
    @FocusState private var typing: Bool

    var text: Binding<String> {
        Binding(
            get: { claim.counters.first?.text ?? "" },
            set: { new in
                let blank = new.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if blank {
                    claim.counters = []
                } else if claim.counters.isEmpty {
                    claim.counters = [Counter(text: String(new.prefix(500)))]
                } else {
                    claim.counters[0].text = String(new.prefix(500))
                }
            })
    }

    var body: some View {
        if open || !claim.counters.isEmpty {
            let chosen = Fallacy.starting(text.wrappedValue)
            VStack(alignment: .leading, spacing: 10) {
                Text("What's wrong with it?").font(.subheadline.weight(.semibold))
                FlowLayout {
                    ForEach(Catalog.fallacies) { fallacy in
                        Chip(text: fallacy.label, selected: chosen == fallacy) {
                            open = true
                            text.wrappedValue = fallacy.toggled(in: text.wrappedValue)
                        }
                        .accessibilityHint(fallacy.text)
                    }
                }
                TextField("Pick a common problem above, or use your own words", text: text, axis: .vertical)
                    .lineLimit(2...8)
                    .textFieldStyle(.roundedBorder)
                    .focused($typing)
                    .accessibilityLabel("What's wrong with claim \(label)?")
                    .onChange(of: typing) { if typing { open = true } }
                Button("Remove my objection", role: .destructive) {
                    typing = false
                    claim.counters = []
                    open = false
                }
                .font(.footnote.weight(.semibold))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sunk, in: RoundedRectangle(cornerRadius: Theme.radius))
        } else {
            Button("Object to this") { open = true }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityLabel("Object to claim \(label)")
        }
    }
}
