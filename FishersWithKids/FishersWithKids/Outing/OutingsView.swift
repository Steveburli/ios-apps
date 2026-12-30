import FWKKit
import SwiftUI

/// Past picks, kept on this phone.
struct OutingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.outings) { outing in
                    VStack(alignment: .leading) {
                        Text(outing.name).font(.headline)
                        Text(LocalTime.text(outing.date, "EEEE, MMM d, yyyy"))
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .onDelete { model.removeOutings(at: $0) }
            }
            .overlay {
                if model.outings.isEmpty {
                    ContentUnavailableView("No outings yet", systemImage: "map",
                                           description: Text("Places you pick show up here."))
                }
            }
            .navigationTitle("Our outings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
