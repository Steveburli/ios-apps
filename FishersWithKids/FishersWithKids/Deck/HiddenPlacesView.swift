import SwiftUI

/// Places swiped Never on this phone.
struct HiddenPlacesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.hiddenPlaces) { place in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(place.name).font(.headline)
                            Text(model.title(model.category(of: place))).font(.footnote).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Button("Restore") { model.restore(place.id) }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .overlay {
                if model.hiddenPlaces.isEmpty {
                    ContentUnavailableView("Nothing hidden", systemImage: "eye",
                                           description: Text("Swipe a card down to hide a place for good."))
                }
            }
            .navigationTitle("Hidden places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
