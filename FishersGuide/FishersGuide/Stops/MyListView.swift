import GuideKit
import MapKit
import SwiftUI
import UniformTypeIdentifiers

/// Your own places, imported from a deck file (from the Mutual app, or saved in Files).
/// They show on the map as gold stars, and when you drive near one the guide speaks its
/// name, which side it's on and your note, just like a tour story.
struct MyListView: View {
    @Environment(GuideModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var working = false
    @State private var message: String?
    @State private var deckToDelete: GuideModel.SavedDeck?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Section {
                    Button {
                        importing = true
                    } label: {
                        Label(working ? "Adding places…" : "Import My List", systemImage: "square.and.arrow.down")
                            .font(.body.weight(.semibold))
                    }
                    .disabled(working)
                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Pick a deck file shared from the Mutual app or saved in Files. Your places are kept on this phone, so alerts work without a connection.")
                }

                if model.decks.isEmpty {
                    Section {
                        Text("No lists yet. Import one and its places show on the map as gold stars.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(model.decks) { deck in
                    Section {
                        ForEach(deck.places) { place in
                            placeRow(place, deck: deck)
                        }
                        Button("Delete This List", role: .destructive) { deckToDelete = deck }
                    } header: {
                        Text(deck.title)
                    } footer: {
                        Text("Imported \(deck.importedAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                }

                Section {
                    Toggle("Speak list alerts", isOn: Binding(get: { !model.listAlertsMuted },
                                                              set: { model.listAlertsMuted = !$0 }))
                    Picker("Alert when within", selection: $model.settings.listRadius) {
                        Text("650 ft").tag(200.0)
                        Text("A quarter mile").tag(400.0)
                        Text("Half a mile").tag(800.0)
                        Text("A mile").tag(1609.0)
                    }
                } header: {
                    Text("Alerts")
                } footer: {
                    Text("When you drive toward a place on your list, the guide says its name, which side of the road it's on, and your note. Each place speaks at most once every six hours.")
                }
            }
            .navigationTitle("My List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                switch result {
                case .success(let url): importFile(url)
                case .failure: message = "That file couldn't be opened."
                }
            }
            .confirmationDialog("Delete \"\(deckToDelete?.title ?? "")\"?", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("Delete List", role: .destructive) {
                    if let deck = deckToDelete { model.deleteDeck(deck.id) }
                    deckToDelete = nil
                }
            } message: {
                Text("Its places come off the map and stop speaking. You can import the file again any time.")
            }
        }
    }

    @ViewBuilder
    private func placeRow(_ place: PlaceDeck.Place, deck: GuideModel.SavedDeck) -> some View {
        if place.location == nil {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                Text("Couldn't find this one on the map")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } else {
            Toggle(isOn: Binding(get: { model.isOn(place, in: deck.id) },
                                 set: { model.setPlace(place.id, in: deck.id, on: $0) })) {
                HStack(spacing: 10) {
                    CategoryBadge(category: .mylist, size: 30, dimmed: !model.isOn(place, in: deck.id))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name)
                        if !place.note.isEmpty {
                            Text(place.note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deckToDelete != nil }, set: { if !$0 { deckToDelete = nil } })
    }

    private func importFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let deck: PlaceDeck
        do {
            let data = try Data(contentsOf: url)
            deck = try PlaceDeck.read(data, fallbackTitle: url.deletingPathExtension().lastPathComponent)
        } catch PlaceDeck.ReadError.noPlaces {
            message = "That file has no places in it."
            return
        } catch {
            message = "That isn't a deck file. Share a deck from Mutual, or see the deck format in the app notes."
            return
        }
        working = true
        message = nil
        let center = model.tour.center
        Task {
            let missing = await model.addDeck(deck) { place in
                await PlaceLookup.find(place, near: center)
            }
            working = false
            let found = deck.places.count - missing
            message = missing == 0
                ? "Added \(found) place\(found == 1 ? "" : "s") from \"\(deck.title)\"."
                : "Added \(found) of \(deck.places.count) places from \"\(deck.title)\". \(missing) couldn't be found on the map."
        }
    }
}

/// Finds a map location for a place that came without one, using its address or name.
/// Needs a connection; returns nil when nothing is found.
enum PlaceLookup {
    @MainActor
    static func find(_ place: PlaceDeck.Place, near center: GeoPoint) async -> GeoPoint? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = place.address ?? place.name
        request.region = MKCoordinateRegion(center: center.coordinate,
                                            latitudinalMeters: 80_000, longitudinalMeters: 80_000)
        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first else { return nil }
        let coordinate = item.placemark.coordinate
        return GeoPoint(lat: coordinate.latitude, lon: coordinate.longitude)
    }
}
